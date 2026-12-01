#!/usr/bin/env python3
"""Aplica cada migración en una única sentencia transaccional de RDS Data API."""

import argparse
from hashlib import sha256
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

MIGRATIONS = Path(__file__).resolve().parents[1] / "db" / "migrations"


def migration_sql(source):
    data = source.read_bytes()
    digest = sha256(data).hexdigest()
    name = source.name
    return f"""DO $gymtastic_migrate$
DECLARE applied text;
BEGIN
  PERFORM pg_advisory_xact_lock(874631521);
  CREATE TABLE IF NOT EXISTS public.aws_schema_migrations (
    name text primary key, sha256 text not null, applied_at timestamptz not null default now()
  );
  SELECT sha256 INTO applied FROM public.aws_schema_migrations WHERE name='{name}';
  IF FOUND THEN
    IF applied <> '{digest}' THEN RAISE EXCEPTION 'Cambió la migración aplicada {name}'; END IF;
    RETURN;
  END IF;
{data.decode("utf-8")}
  INSERT INTO public.aws_schema_migrations(name,sha256) VALUES ('{name}','{digest}');
END
$gymtastic_migrate$;"""


def apply_remote(args, sql):
    request = {
        "resourceArn": args.cluster_arn,
        "secretArn": args.secret_arn,
        "database": args.database,
        "sql": sql,
        "continueAfterTimeout": True,
    }
    with tempfile.NamedTemporaryFile("w", suffix=".json") as handle:
        json.dump(request, handle)
        handle.flush()
        command = ["aws", "rds-data", "execute-statement", "--region", args.region,
                   "--no-cli-pager", "--cli-input-json", f"file://{handle.name}"]
        for delay in (1, 2, 4, 8, 12, None):
            result = subprocess.run(command, text=True, capture_output=True,
                                    env={**os.environ, "AWS_MAX_ATTEMPTS": "1"})
            if result.returncode == 0:
                return
            if delay is None or not any(code in result.stderr for code in ("DatabaseResumingException", "StatementTimeoutException")):
                raise SystemExit(result.stderr.strip() or "Falló RDS Data API.")
            time.sleep(delay)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cluster-arn")
    parser.add_argument("--secret-arn")
    parser.add_argument("--database", default="gymtastic")
    parser.add_argument("--region", default=os.environ.get("AWS_REGION", "us-east-1"))
    parser.add_argument("--local-sql", action="store_true", help="Escribe el SQL para psql local.")
    args = parser.parse_args()
    if not args.local_sql and not (args.cluster_arn and args.secret_arn):
        parser.error("Se necesitan --cluster-arn y --secret-arn.")
    for file in sorted(MIGRATIONS.glob("*.sql")):
        sql = migration_sql(file)
        if args.local_sql:
            print(sql)
        else:
            apply_remote(args, sql)
            print(f"Aplicada o verificada {file.name}")


if __name__ == "__main__":
    main()
