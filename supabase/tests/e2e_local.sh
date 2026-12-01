#!/usr/bin/env bash
# Disposable, offline-only integration stack. All credentials are generated per run.
set -euo pipefail
cd "$(dirname "$0")/../.."
prefix="gymder-e2e-$$"
network="$prefix-net"
db="$prefix-db"
auth="$prefix-auth"
rest="$prefix-rest"
storage="$prefix-storage"
realtime="$prefix-realtime"
gateway="$prefix-gateway"
tmp=$(mktemp -d "${PWD}/.gymder-e2e.XXXXXXXX")
cleanup() {
  docker rm -f "$gateway" "$realtime" "$storage" "$rest" "$auth" "$db" >/dev/null 2>&1 || true
  docker network rm "$network" >/dev/null 2>&1 || true
  rm -rf "$tmp"
}
trap cleanup EXIT
for image in postgres:17.12.0.000 postgrest:v16.5 gotrue:v2.198.0 storage-api:v1.96.0 realtime:v2.167.0 kong:2.8.1; do
  docker image inspect "public.ecr.aws/supabase/$image" >/dev/null
done
db_password=$(openssl rand -hex 24)
jwt_secret=$(openssl rand -hex 32)
secret_key_base=$(openssl rand -hex 48)
db_enc_key=$(openssl rand -hex 8)
# JWTs contain only disposable local roles and are never saved in the repository.
export GYMDER_LOCAL_JWT_SECRET="$jwt_secret"
keys=$(python3 - <<'PY'
import base64, hashlib, hmac, json, os, time
secret = os.environ['GYMDER_LOCAL_JWT_SECRET'].encode()
def enc(x): return base64.urlsafe_b64encode(x).rstrip(b'=').decode()
def token(role):
    head = enc(b'{"alg":"HS256","typ":"JWT"}')
    body = enc(json.dumps({'role': role, 'iss': 'supabase', 'iat': int(time.time()), 'exp': int(time.time()) + 3600}, separators=(',', ':')).encode())
    sig = enc(hmac.new(secret, (head + '.' + body).encode(), hashlib.sha256).digest())
    return head + '.' + body + '.' + sig
print(token('anon'))
print(token('service_role'))
PY
)
anon_key=${keys%%$'\n'*}
service_key=${keys#*$'\n'}
unset keys GYMDER_LOCAL_JWT_SECRET
docker network create "$network" >/dev/null
docker run -d --pull=never --name "$db" --network "$network" -e POSTGRES_PASSWORD="$db_password" public.ecr.aws/supabase/postgres:17.12.0.000 >/dev/null
for _ in {1..90}; do
  if docker exec "$db" pg_isready -U supabase_admin -d postgres >/dev/null 2>&1; then break; fi
  sleep 1
done
sleep 3
for _ in {1..30}; do
  if docker exec "$db" psql -U supabase_admin -d postgres -Atc 'select 1' >/dev/null 2>&1; then break; fi
  sleep 1
done
docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres >/dev/null <<SQL
alter role supabase_auth_admin password '$db_password';
alter role supabase_storage_admin password '$db_password';
alter role authenticator password '$db_password';
create schema if not exists _realtime;
SQL
docker run -d --pull=never --name "$auth" --network "$network" \
  -e GOTRUE_API_HOST=0.0.0.0 -e GOTRUE_API_PORT=9999 \
  -e API_EXTERNAL_URL=http://127.0.0.1 -e GOTRUE_SITE_URL=http://127.0.0.1 \
  -e GOTRUE_DB_DRIVER=postgres -e GOTRUE_DB_DATABASE_URL="postgres://supabase_auth_admin:$db_password@$db:5432/postgres?sslmode=disable" \
  -e GOTRUE_JWT_SECRET="$jwt_secret" -e GOTRUE_JWT_AUD=authenticated -e GOTRUE_JWT_DEFAULT_GROUP_NAME=authenticated \
  -e GOTRUE_EXTERNAL_EMAIL_ENABLED=true -e GOTRUE_MAILER_AUTOCONFIRM=true -e GOTRUE_DISABLE_SIGNUP=false \
  public.ecr.aws/supabase/gotrue:v2.198.0 >/dev/null
for _ in {1..90}; do
  if docker exec "$db" psql -U supabase_admin -d postgres -Atc "select to_regclass('auth.users') is not null" 2>/dev/null | grep -qx t; then break; fi
  sleep 1
done
docker run -d --pull=never --name "$rest" --network "$network" \
  -e PGRST_DB_URI="postgres://authenticator:$db_password@$db:5432/postgres" \
  -e PGRST_DB_SCHEMAS=public,storage,graphql_public -e PGRST_DB_ANON_ROLE=anon -e PGRST_JWT_SECRET="$jwt_secret" \
  public.ecr.aws/supabase/postgrest:v16.5 >/dev/null
docker run -d --pull=never --name "$storage" --network "$network" \
  -e DATABASE_URL="postgres://supabase_storage_admin:$db_password@$db:5432/postgres?sslmode=disable" \
  -e PGRST_JWT_SECRET="$jwt_secret" -e ANON_KEY="$anon_key" -e SERVICE_KEY="$service_key" \
  -e POSTGREST_URL="http://$rest:3000" -e REGION=local -e GLOBAL_S3_BUCKET=local \
  -e FILE_SIZE_LIMIT=52428800 -e STORAGE_BACKEND=file -e FILE_STORAGE_BACKEND_PATH=/tmp/storage -e TENANT_ID=local -e IS_MULTITENANT=false \
  public.ecr.aws/supabase/storage-api:v1.96.0 >/dev/null
for _ in {1..90}; do
  if docker exec "$db" psql -U supabase_admin -d postgres -Atc "select to_regclass('storage.objects') is not null" 2>/dev/null | grep -qx t; then break; fi
  sleep 1
done
for file in supabase/migrations/*.sql; do
  printf 'Applying %s\n' "$file"
  docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres < "$file" >/dev/null
done
docker exec -i "$db" psql -v ON_ERROR_STOP=1 -U supabase_admin -d postgres < supabase/seed.sql >/dev/null
docker run -d --pull=never --name "$realtime" --network "$network" --network-alias realtime-dev.localhost \
  -e PORT=4000 -e DB_HOST="$db" -e DB_PORT=5432 -e DB_USER=supabase_admin -e DB_PASSWORD="$db_password" -e DB_NAME=postgres \
  -e DB_AFTER_CONNECT_QUERY='SET search_path TO _realtime' -e DB_ENC_KEY="$db_enc_key" -e API_JWT_SECRET="$jwt_secret" \
  -e METRICS_JWT_SECRET="$jwt_secret" -e SECRET_KEY_BASE="$secret_key_base" -e ERL_AFLAGS='-proto_dist inet_tcp' -e DNS_NODES="''" -e APP_NAME=realtime \
  -e SEED_SELF_HOST=true -e RUN_JANITOR=true \
  public.ecr.aws/supabase/realtime:v2.167.0 >/dev/null
cat > "$tmp/kong.yml" <<YAML
_format_version: '2.1'
services:
  - name: auth
    url: http://$auth:9999/
    routes:
      - name: auth-route
        paths: [/auth/v1/]
        strip_path: true
  - name: rest
    url: http://$rest:3000/
    routes:
      - name: rest-route
        paths: [/rest/v1/]
        strip_path: true
  - name: storage
    url: http://$storage:5000/
    routes:
      - name: storage-route
        paths: [/storage/v1/]
        strip_path: true
  - name: realtime
    url: http://realtime-dev.localhost:4000/socket/
    routes:
      - name: realtime-route
        paths: [/realtime/v1/]
        strip_path: true
YAML
docker run -d --pull=never --name "$gateway" --network "$network" -p 127.0.0.1::8000 \
  -v "$tmp/kong.yml:/opt/kong/kong.yml:ro" -e KONG_DATABASE=off -e KONG_DECLARATIVE_CONFIG=/opt/kong/kong.yml \
  -e KONG_PROXY_LISTEN=0.0.0.0:8000 -e KONG_ADMIN_LISTEN=off \
  public.ecr.aws/supabase/kong:2.8.1 >/dev/null
sleep 12
port=$(docker port "$gateway" 8000/tcp | sed 's/.*://')
export GYMDER_E2E_URL="http://127.0.0.1:$port" GYMDER_E2E_ANON_KEY="$anon_key"
flutter test --no-pub test_e2e
