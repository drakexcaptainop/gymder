"""Entradas de Lambda para RPC, Cognito y limpieza de cuentas."""

import base64
from functools import lru_cache
import json
import logging
import math
import os

from contract import RANGES, ROUTES, arguments, render
from data import DataApi, aws_error_code
from errors import ApiError, invalid, missing
from identity import Identity, PublicTokens
from media import Media

LOG = logging.getLogger(__name__)
LOG.setLevel(logging.INFO)


@lru_cache
def aws(service):
    import boto3
    from botocore.config import Config

    # Data API escribe sin claves de idempotencia. Su único reintento seguro se
    # controla en DataApi para DatabaseResumingException.
    if service == "rds-data":
        config = Config(connect_timeout=2, read_timeout=22, retries={"total_max_attempts": 1})
    elif service == "s3":
        config = Config(signature_version="s3v4", s3={"addressing_style": "virtual"})
    else:
        config = Config(connect_timeout=2, read_timeout=5, retries={"total_max_attempts": 2, "mode": "standard"})
    return boto3.client(service, config=config)


@lru_cache
def database():
    return DataApi(aws("rds-data"), os.environ["DB_CLUSTER_ARN"], os.environ["DB_SECRET_ARN"], os.environ["DB_NAME"])


@lru_cache
def media():
    return Media(aws("s3"), database(), os.environ["PUBLIC_BUCKET"], os.environ["PRIVATE_BUCKET"], os.environ["CDN_URL"])


@lru_cache
def tokens():
    return PublicTokens(os.environ["JWT_ISSUER"], os.environ["JWT_AUDIENCE"])


def json_response(status, body):
    return {
        "statusCode": status,
        "headers": {"content-type": "application/json; charset=utf-8", "cache-control": "no-store"},
        "body": json.dumps(body, ensure_ascii=False, separators=(",", ":"), allow_nan=False),
    }


def invalid_constant(_):
    raise ValueError("constante JSON no válida")


def finite_float(raw):
    value = float(raw)
    if not math.isfinite(value):
        raise ValueError("número JSON fuera de rango")
    return value


def request_body(event):
    try:
        raw = event.get("body") or "{}"
        if event.get("isBase64Encoded"):
            raw = base64.b64decode(raw, validate=True)
        return json.loads(raw, parse_constant=invalid_constant, parse_float=finite_float)
    except (ValueError, TypeError) as error:
        raise invalid(message="El cuerpo no es JSON válido.") from error


def handle_http(event, context, dispatch, *, identity_loader=tokens):
    route = (event.get("rawPath") or "").removeprefix("/v1/")
    try:
        method = event.get("requestContext", {}).get("http", {}).get("method")
        spec = ROUTES.get(route)
        if not spec or method != "POST":
            raise missing()
        identity = identity_loader().from_event(event, spec.public)
        data = arguments(route, spec, request_body(event), identity)
        result = dispatch(route, identity, data, context)
        if route == "coach-analytics/getDashboardMetrics":
            result["range"] = next(name for name, days in RANGES.items() if days == data["range"])
        return json_response(200, {"data": result})
    except ApiError as error:
        return json_response(error.status, error.body)
    except Exception as error:
        # Excluye cuerpo, token, URL firmada y mensajes de terceros.
        LOG.error("Error de RPC ruta=%s clase=%s aws=%s", route if route in ROUTES else "-", type(error).__name__, aws_error_code(error))
        return json_response(500, {"error": {
            "code": "internal", "message": "No se pudo completar la operación.", "detail": "internal_error",
        }})


def rpc_dispatch(route, identity, data, _context):
    if route == "media/presign":
        return media().presign(identity, **data)
    if route == "media/deleteMedia":
        return media().delete(identity, data["storage_path"])
    if route == "media/resolveDisplayUrl":
        return media().resolve(identity, data["url"])
    if route == "account/deleteAccount":
        raise missing()
    result = database().rpc(identity, route, data)
    return render(ROUTES[route].result, result, lambda ref: media().sign_message(ref))


def api(event, context):
    return handle_http(event, context, rpc_dispatch)


def enqueue_self(context, payload):
    result = aws("lambda").invoke(
        FunctionName=context.invoked_function_arn, InvocationType="Event",
        Payload=json.dumps(payload).encode("utf-8"),
    )
    if result["StatusCode"] != 202:
        raise RuntimeError("No se pudo encolar la operación")


def cognito_trigger(event, context):
    if "provisionProfile" in event:
        database().provision(Identity.from_attributes(event["provisionProfile"]))
        return {}
    attributes = event["request"]["userAttributes"]
    source = event["triggerSource"]
    if source.startswith("PreSignUp_"):
        if attributes.get("custom:role", "student") not in ("student", "coach"):
            raise ValueError("El rol debe ser student o coach.")
    if source in ("PostConfirmation_ConfirmSignUp", "PostConfirmation_ConfirmForgotPassword"):
        # Cognito espera cinco segundos por triggers síncronos. La escritura
        # puede tardar más si Aurora está en pausa.
        attrs = {key: attributes[key] for key in ("sub", "name", "email", "custom:role") if key in attributes}
        enqueue_self(context, {"provisionProfile": attrs})
    return event


def delete_resources(identity):
    gallery_ids = database().rpc(identity, "account/deleteAccount", {})
    media().delete_account_objects(identity.sub, gallery_ids)
    client = aws("cognito-idp")
    try:
        user = {"UserPoolId": os.environ["USER_POOL_ID"], "Username": identity.username}
        attributes = client.admin_get_user(**user)["UserAttributes"]
        if any(item["Name"] == "sub" and item["Value"] == identity.sub for item in attributes):
            client.admin_delete_user(**user)
    except client.exceptions.UserNotFoundException:
        pass


def delete_dispatch(route, identity, _body, context):
    if route != "account/deleteAccount":
        raise missing()
    # La tarea asíncrona reintenta si API Gateway vence o una llamada externa
    # falla. Las dos ejecuciones son idempotentes por sub y prefijo.
    enqueue_self(context, {"deleteAccount": {"sub": identity.sub, "username": identity.username}})
    return delete_resources(identity)


def account(event, context):
    if "deleteAccount" in event:
        item = event["deleteAccount"]
        delete_resources(Identity(item["sub"], "", "", item["username"]))
        return {}
    if event.get("source") == "aws.s3" and event.get("detail-type") == "Object Created":
        detail = event["detail"]
        media().remove_late_upload(detail["bucket"]["name"], detail["object"]["key"])
        return {}
    return handle_http(event, context, delete_dispatch)
