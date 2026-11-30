#!/usr/bin/env bash
# Disposable, offline stack for schema verification. Never points at a cloud project.
set -euo pipefail
cd "$(dirname "$0")/../.."
network=tests_network_gymder
db=tests_db_gymder
auth=tests_auth_gymder
storage=tests_storage_gymder
for image in postgres:17.12.0.000 gotrue:v2.198.0 storage-api:v1.96.0; do
  docker image inspect "public.ecr.aws/supabase/$image" >/dev/null
done
cleanup() {
  docker rm -f "$storage" "$auth" "$db" >/dev/null 2>&1 || true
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
  if docker exec "$db" psql -U supabase_admin -d postgres -Atc "select to_regclass('auth.users') is not null" | grep -qx t; then break; fi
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
  if docker exec "$db" psql -U supabase_admin -d postgres -Atc "select to_regclass('storage.objects') is not null" | grep -qx t; then break; fi
  sleep 1
done
docker exec "$db" psql -U supabase_admin -d postgres -Atc "select to_regclass('storage.objects') is not null and to_regclass('storage.buckets') is not null" | grep -qx t
for file in supabase/migrations/*.sql; do
  printf 'Applying %s\n' "$file"
  docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres < "$file" >/dev/null
done
for _ in 1 2; do
  docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres < supabase/seed.sql >/dev/null
done
for file in supabase/tests/*.sql; do
  printf 'Testing %s\n' "$file"
  docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres < "$file" >/dev/null
done
printf 'Local schema tests passed.\n'
