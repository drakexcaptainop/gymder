#!/usr/bin/env bash
# Disposable, offline stack for schema verification. Never points at a cloud project.
set -euo pipefail
cd "$(dirname "$0")/../.."
network=tests_network_$$_gymder
db=tests_db_$$_gymder
auth=tests_auth_$$_gymder
storage=tests_storage_$$_gymder
for image in postgres:17.12.0.000 gotrue:v2.198.0 storage-api:v1.96.0; do
  docker image inspect "public.ecr.aws/supabase/$image" >/dev/null
done
cleanup() {
  docker rm -fv "$storage" "$auth" "$db" >/dev/null 2>&1 || true
  docker network rm "$network" >/dev/null 2>&1 || true
}
trap cleanup EXIT
docker network create "$network" >/dev/null
db_password=$(openssl rand -hex 24)
jwt_secret=$(openssl rand -hex 32)
docker run -d --pull=never --name "$db" --network "$network" \
  -e POSTGRES_PASSWORD="$db_password" \
  public.ecr.aws/supabase/postgres:17.12.0.000 >/dev/null
for _ in {1..90}; do
  if docker exec "$db" pg_isready -U supabase_admin -d postgres >/dev/null 2>&1; then break; fi
  sleep 1
done
docker exec "$db" pg_isready -U supabase_admin -d postgres >/dev/null
# The image restarts PostgreSQL once after initializing a fresh data directory.
sleep 3
for _ in {1..30}; do
  if docker exec "$db" psql -U supabase_admin -d postgres -Atc "select 1" >/dev/null 2>&1; then break; fi
  sleep 1
done
docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres >/dev/null <<SQL
alter role supabase_auth_admin password '$db_password';
alter role supabase_storage_admin password '$db_password';
SQL
docker run -d --pull=never --name "$auth" --network "$network" \
  -e GOTRUE_API_HOST=0.0.0.0 -e GOTRUE_API_PORT=9999 \
  -e API_EXTERNAL_URL=http://localhost:9999 -e GOTRUE_SITE_URL=http://localhost:3000 \
  -e GOTRUE_DB_DRIVER=postgres \
  -e GOTRUE_DB_DATABASE_URL="postgres://supabase_auth_admin:$db_password@$db:5432/postgres?sslmode=disable" \
  -e GOTRUE_JWT_SECRET="$jwt_secret" -e GOTRUE_JWT_AUD=authenticated \
  -e GOTRUE_JWT_DEFAULT_GROUP_NAME=authenticated \
  -e GOTRUE_EXTERNAL_EMAIL_ENABLED=true -e GOTRUE_DISABLE_SIGNUP=false \
  public.ecr.aws/supabase/gotrue:v2.198.0 >/dev/null
for _ in {1..90}; do
  if docker exec "$db" psql -U supabase_admin -d postgres -Atc "select to_regclass('auth.users') is not null" 2>/dev/null | grep -qx t; then break; fi
  sleep 1
done
docker exec "$db" psql -U supabase_admin -d postgres -Atc "select to_regclass('auth.users') is not null" | grep -qx t
docker run -d --pull=never --name "$storage" --network "$network" \
  -e DATABASE_URL="postgres://supabase_storage_admin:$db_password@$db:5432/postgres?sslmode=disable" \
  -e PGRST_JWT_SECRET="$jwt_secret" -e ANON_KEY=local-placeholder -e SERVICE_KEY=local-placeholder \
  -e POSTGREST_URL=http://localhost:3000 -e REGION=local -e GLOBAL_S3_BUCKET=local \
  -e STORAGE_BACKEND=file -e FILE_STORAGE_BACKEND_PATH=/tmp/storage \
  -e TENANT_ID=local -e IS_MULTITENANT=false \
  public.ecr.aws/supabase/storage-api:v1.96.0 >/dev/null
for _ in {1..90}; do
  if docker exec "$db" psql -U supabase_admin -d postgres -Atc "select to_regclass('storage.objects') is not null" 2>/dev/null | grep -qx t; then break; fi
  sleep 1
done
docker exec "$db" psql -U supabase_admin -d postgres -Atc "select to_regclass('storage.objects') is not null and to_regclass('storage.buckets') is not null" | grep -qx t
for file in supabase/migrations/*.sql; do
  printf 'Applying %s\n' "$file"
  docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres < "$file" >/dev/null
done
docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres < supabase/seed.sql >/dev/null
seed_snapshot=$(docker exec "$db" psql -U supabase_admin -d postgres -Atc "select md5(string_agg(id::text || updated_at::text, ',' order by id)) from public.coaches")
docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres < supabase/seed.sql >/dev/null
[[ $seed_snapshot = "$(docker exec "$db" psql -U supabase_admin -d postgres -Atc "select md5(string_agg(id::text || updated_at::text, ',' order by id)) from public.coaches")" ]]
for file in supabase/tests/*.sql; do
  printf 'Testing %s\n' "$file"
  docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres < "$file" >/dev/null
done
node --disable-warning=ExperimentalWarning supabase/tests/delete_account_cors.cjs
# Force overlap between two transactions racing for the fifth active slot.
docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres >/dev/null <<'SQL'
delete from public.plans where coach_id='20000000-0000-4000-8000-000000000001';
insert into public.plans(coach_id,tier,title,price,currency_code)
select '20000000-0000-4000-8000-000000000001','start','Race ' || n,1,'BOB' from generate_series(1,4) n;
SQL
(
  docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres >/dev/null <<'SQL'
begin;
insert into public.plans(coach_id,tier,title,price,currency_code) values ('20000000-0000-4000-8000-000000000001','start','Race first',1,'BOB');
select pg_sleep(2);
commit;
SQL
) &
first_pid=$!
sleep 1
if docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres >/dev/null 2>&1 <<'SQL'
insert into public.plans(coach_id,tier,title,price,currency_code) values ('20000000-0000-4000-8000-000000000001','start','Race second',1,'BOB');
SQL
then
  echo 'Concurrent sixth plan unexpectedly succeeded' >&2
  exit 1
fi
wait "$first_pid"
[[ $(docker exec "$db" psql -U supabase_admin -d postgres -Atc "select count(*) from public.plans where coach_id='20000000-0000-4000-8000-000000000001' and status='active'") = 5 ]]
# Re-running seed when the demo coach already has the maximum gallery size and
# five plans must not fire limit triggers for already-present seed rows.
docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres >/dev/null <<'SQL'
delete from public.plans where coach_id='20000000-0000-4000-8000-000000000001';
insert into public.plans(id,coach_id,tier,title,price,currency_code,is_popular)
values ('50000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','start','Plan fuerza',150,'BOB',true);
insert into public.plans(coach_id,tier,title,price,currency_code)
select '20000000-0000-4000-8000-000000000001','start','Additional ' || n,1,'BOB' from generate_series(1,4) n;
insert into public.coach_media(coach_id,image_url,sort_order)
select '20000000-0000-4000-8000-000000000001','https://example.invalid/additional-' || n,n+2 from generate_series(1,3) n;
SQL
docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres < supabase/seed.sql >/dev/null
# Direct super-request and swipe share one locked UTC-day budget.
docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres >/dev/null <<'SQL'
insert into auth.users(id,aud,role,created_at,updated_at) values ('96000000-0000-4000-8000-000000000001','authenticated','authenticated',now(),now());
insert into public.profiles(id,full_name) values ('96000000-0000-4000-8000-000000000001','Concurrency Test');
SQL
(
 docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres >/dev/null <<'SQL'
begin;
select set_config('request.jwt.claim.sub','96000000-0000-4000-8000-000000000001',true);
set local role authenticated;
insert into public.contact_requests(student_id,coach_id,is_super_interest) values ('96000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001',true);
select pg_sleep(2);
commit;
SQL
) &
first_pid=$!
sleep 1
if docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres >/dev/null 2>&1 <<'SQL'
begin;
select set_config('request.jwt.claim.sub','96000000-0000-4000-8000-000000000001',true);
set local role authenticated;
select public.record_swipe('20000000-0000-4000-8000-000000000002','super_interest','concurrent');
commit;
SQL
then
 echo 'Concurrent super-interest limit unexpectedly bypassed' >&2
 exit 1
fi
wait "$first_pid"
[[ $(docker exec "$db" psql -U supabase_admin -d postgres -Atc "select count(*) from private.super_interest_usage where student_id='96000000-0000-4000-8000-000000000001'") = 1 ]]
printf 'Local schema tests and concurrent plan and super-interest limits passed.\n'
