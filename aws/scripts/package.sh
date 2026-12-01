#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
  printf 'Uso: %s BUCKET_ARTEFACTOS [REGIÓN]\n' "$0" >&2
  exit 2
fi
bucket=$1
region=${2:-${AWS_REGION:-us-east-1}}
aws_root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

digest=$(python3 -c '
from hashlib import sha256
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo
import sys

source, destination = map(Path, sys.argv[1:])
with ZipFile(destination, "w") as archive:
    for file in sorted(source.glob("*.py")):
        entry = ZipInfo(file.name, (2020, 1, 1, 0, 0, 0))
        archive.writestr(entry, file.read_bytes(), compress_type=ZIP_DEFLATED)
print(sha256(destination.read_bytes()).hexdigest())
' "$aws_root/lambda" "$work/lambda.zip")
key="lambda/$digest.zip"
aws s3 cp "$work/lambda.zip" "s3://$bucket/$key" --region "$region" --sse AES256 --only-show-errors
printf '%s\n' "$key"
