#!/usr/bin/env python3
"""Comprueba el flujo Cognito → API → S3 → CloudFront en un stack ya desplegado."""

import argparse
from getpass import getpass
import json
import os
import re
from secrets import token_urlsafe
import struct
import subprocess
import tempfile
import time
from urllib.error import HTTPError
from urllib.request import Request, urlopen
from uuid import uuid4
import zlib


def aws(region, service, operation, payload):
    with tempfile.NamedTemporaryFile("w", suffix=".json") as handle:
        json.dump(payload, handle)
        handle.flush()
        result = subprocess.run(
            ["aws", service, operation, "--region", region, "--no-cli-pager", "--output", "json",
             "--cli-input-json", f"file://{handle.name}"],
            capture_output=True, text=True,
        )
    if result.returncode:
        match = re.search(r"An error occurred \(([A-Za-z0-9_]+)\)", result.stderr)
        code = match.group(1) if match else "error de CLI"
        raise RuntimeError(f"Falló {service} {operation} ({code}).")
    return json.loads(result.stdout or "{}")


def outputs(region, name):
    stack, = aws(region, "cloudformation", "describe-stacks", {"StackName": name})["Stacks"]
    return {item["OutputKey"]: item["OutputValue"] for item in stack["Outputs"]}


def png():
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    return (b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(b"\0\x20\x7a\xc5")) + chunk(b"IEND", b""))


def request(url, method, headers=None, data=None):
    try:
        with urlopen(Request(url, data, headers or {}, method=method), timeout=38) as result:
            return result.read()
    except HTTPError as error:
        # HTTPError imprime la URL, que puede incluir una firma válida.
        raise RuntimeError(f"Falló una solicitud {method} (HTTP {error.code}).") from None


def run(args):
    auth = outputs(args.region, f"gymder-{args.stage}-auth")
    api = outputs(args.region, f"gymder-{args.stage}-api")["ApiUrl"]
    client = auth["UserPoolClientId"]
    pool = auth["UserPoolId"]
    password = "Gymtastic9-" + token_urlsafe(24)
    email = args.email.strip().lower()

    def cognito(operation, **payload):
        return aws(args.region, "cognito-idp", operation, payload)

    def login():
        return cognito("initiate-auth", ClientId=client, AuthFlow="USER_PASSWORD_AUTH",
                       AuthParameters={"USERNAME": email, "PASSWORD": password})["AuthenticationResult"]["IdToken"]

    def rpc(path, body):
        return json.loads(request(
            f"{api}/v1/{path}", "POST",
            {"Authorization": "Bearer " + token, "Content-Type": "application/json"},
            json.dumps(body).encode(),
        ))["data"]

    token = None
    cognito("sign-up", ClientId=client, Username=email, Password=password, UserAttributes=[
        {"Name": "email", "Value": email}, {"Name": "name", "Value": "Prueba Gymtastic"},
        {"Name": "custom:role", "Value": "student"},
    ])
    try:
        if args.admin_confirm:
            cognito("admin-confirm-sign-up", UserPoolId=pool, Username=email)
        else:
            cognito("confirm-sign-up", ClientId=client, Username=email,
                    ConfirmationCode=getpass("Código de alta por email: ").strip())
        token = login()
        profile = rpc("account/getProfile", {})
        if profile["role"] != "student":
            raise RuntimeError("Cognito no aprovisionó el rol de prueba.")
        image = png()
        signed = rpc("media/presign", {
            "bucket": "avatars", "path": f"avatars/{profile['id']}/{uuid4()}.png",
            "contentType": "image/png", "sizeBytes": len(image),
        })
        request(signed["uploadUrl"], "PUT", {"Content-Type": "image/png", "Content-Length": str(len(image))}, image)
        if request(signed["publicUrl"], "GET") != image:
            raise RuntimeError("La foto servida por CloudFront difiere del archivo subido.")
        print("Registro, confirmación, sesión, PUT firmado y lectura CloudFront correctos.")
        if args.check_recovery:
            cognito("forgot-password", ClientId=client, Username=email)
            password = "Gymtastic9-" + token_urlsafe(24)
            cognito("confirm-forgot-password", ClientId=client, Username=email, Password=password,
                    ConfirmationCode=getpass("Código de recuperación por email: ").strip())
            token = login()
            print("Recuperación y login con contraseña nueva correctos.")
    finally:
        if token and not args.keep_account:
            rpc("account/deleteAccount", {})
            print("Cuenta y archivos de prueba eliminados.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stage", choices=("dev", "prod"), default="dev")
    parser.add_argument("--region", default=os.environ.get("AWS_REGION", "us-east-1"))
    parser.add_argument("--email", required=True, help="Correo nuevo dedicado a la prueba.")
    parser.add_argument("--admin-confirm", action="store_true", help="Confirmación administrativa solo en dev.")
    parser.add_argument("--check-recovery", action="store_true", help="Verifica también el código de recuperación por email.")
    parser.add_argument("--keep-account", action="store_true")
    args = parser.parse_args()
    if args.admin_confirm and (args.stage != "dev" or args.check_recovery):
        parser.error("--admin-confirm solo se permite en dev y no verifica el email para recuperación.")
    try:
        run(args)
    except (RuntimeError, OSError, ValueError, KeyError) as error:
        raise SystemExit(str(error)) from None


if __name__ == "__main__":
    main()
