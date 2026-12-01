"""Transporte parametrizado por RDS Data API."""

import json
import time

from errors import database_error, unavailable


# Un registro de Data API admite 64 KiB. Cada fragmento usa hasta 48 KiB
# en UTF-8 y formatRecordsAs=JSON amplía el total disponible a 10 MiB.
RPC = """
WITH result AS MATERIALIZED (
    SELECT private.rpc(CAST(:actor AS uuid), :name, :role, :route, CAST(:body AS jsonb))::text AS payload
)
SELECT substr(payload, offset_in, 12000) AS fragment
FROM result CROSS JOIN LATERAL generate_series(1, length(payload), 12000) offset_in
ORDER BY offset_in
"""


def aws_error_code(exc):
    return getattr(exc, "response", {}).get("Error", {}).get("Code")


def parameter(name, value):
    return {"name": name, "value": {"isNull": True} if value is None else {"stringValue": value}}


class DataApi:
    def __init__(self, client, cluster, secret, database, *, sleep=time.sleep):
        self.client = client
        self.connection = {"resourceArn": cluster, "secretArn": secret, "database": database}
        self.sleep = sleep

    def execute(self, sql, parameters):
        for delay in (0.5, 1, 2, 3, 4, 4, 4, None):
            try:
                response = self.client.execute_statement(
                    **self.connection,
                    sql=sql,
                    parameters=[parameter(name, value) for name, value in parameters.items()],
                    formatRecordsAs="JSON",
                )
                return json.loads(response.get("formattedRecords", "[]"))
            except Exception as exc:
                # Este rechazo ocurre antes de ejecutar la sentencia. Otros errores
                # de transporte pueden haber confirmado una escritura ya aplicada.
                if aws_error_code(exc) != "DatabaseResumingException":
                    raise
                if delay is None:
                    raise unavailable() from exc
                self.sleep(delay)

    def rpc(self, identity, route, body):
        parameters = {
            "actor": identity.sub if identity else None,
            "name": identity.name if identity else None,
            "role": identity.role if identity else None,
            "route": route,
            "body": json.dumps(body, ensure_ascii=False, separators=(",", ":"), allow_nan=False),
        }
        result = self.execute(RPC, parameters)
        payload = json.loads("".join(row["fragment"] for row in result))
        if "db_error" in payload:
            raise database_error(payload["db_error"])
        return payload["data"]

    def provision(self, identity):
        self.execute(
            "SELECT private.provision_profile(CAST(:actor AS uuid), :name, :role)::text AS result",
            {"actor": identity.sub, "name": identity.name, "role": identity.role},
        )

    def deleted_media_owner(self, prefix, owner):
        rows = self.execute(
            "SELECT private.deleted_media_owner(:prefix, CAST(:owner AS uuid)) AS deleted",
            {"prefix": prefix, "owner": owner},
        )
        return rows[0]["deleted"]
