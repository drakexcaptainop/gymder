#!/usr/bin/env bash
set -euo pipefail

aws_root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
container="gymtastic-sql-$(basename "$work" | tr -cd '[:alnum:]' | tr '[:upper:]' '[:lower:]')"
trap 'docker rm -f "$container" >/dev/null 2>&1 || true; rm -rf "$work"' EXIT

docker run --detach --rm --name "$container" -e POSTGRES_HOST_AUTH_METHOD=trust -e TZ=UTC \
  --mount "type=bind,src=$aws_root/db/tests,dst=/suite,readonly" postgres:16 >/dev/null
for attempt in {1..30}; do
  if docker exec "$container" pg_isready -h 127.0.0.1 -U postgres >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

sql() { docker exec -i "$container" psql -Xq -U postgres -v ON_ERROR_STOP=1 "$@"; }
python3 "$aws_root/scripts/migrate.py" --local-sql | sql >/dev/null
python3 "$aws_root/scripts/migrate.py" --local-sql | sql >/dev/null 2>&1
sql -f /suite/_seed.sql >/dev/null
sql -f /suite/_seed.sql >/dev/null
for test_file in "$aws_root/db/tests/"[a-z]*.sql; do
  sql -f "/suite/$(basename "$test_file")" >/dev/null
  printf 'OK %s\n' "$(basename "$test_file")"
done

coach=20000000-0000-4000-8000-000000000001
sql -c "delete from public.plans where coach_id='$coach';
  insert into public.plans(coach_id,tier,title,price,currency_code)
    select '$coach','start','Plan '||i,10,'BOB' from generate_series(1,4) i;" >/dev/null
competing_plan() {
  sql -c "begin; insert into public.plans(coach_id,tier,title,price,currency_code)
    values('$coach','start','Concurrente $1',10,'BOB'); select pg_sleep(1); commit;" >"$work/plan-$1" 2>&1
}
competing_plan a & pid_a=$!
competing_plan b & pid_b=$!
status_a=0
status_b=0
wait "$pid_a" || status_a=$?
wait "$pid_b" || status_b=$?
if [[ $status_a -eq 0 && $status_b -ne 0 ]]; then
  grep -q plan_limit_reached "$work/plan-b"
elif [[ $status_b -eq 0 && $status_a -ne 0 ]]; then
  grep -q plan_limit_reached "$work/plan-a"
else
  cat "$work/plan-a" "$work/plan-b" >&2
  exit 1
fi
[[ $(sql -Atc "select count(*) from public.plans where coach_id='$coach' and status='active'") == 5 ]]
printf 'OK límite concurrente de cinco planes\n'
