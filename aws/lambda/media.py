"""Almacenamiento público en CloudFront y referencias privadas para chat y documentos."""

from dataclasses import dataclass
import re
from urllib.parse import quote, urlsplit
from uuid import UUID

from errors import ARGUMENTS, ApiError, invalid

MIB = 1024 * 1024
IMAGES = {"image/jpeg": ("jpg", "jpeg"), "image/png": ("png",), "image/webp": ("webp",)}
VIDEOS = {
    "video/mp4": ("mp4",), "video/quicktime": ("mov",), "video/webm": ("webm",),
    "video/3gpp": ("3gp", "3gpp"),
}
PREFIXES = {"avatars": "avatars", "coach-gallery": "gallery", "verification-docs": "verification", "chat-media": "chat"}
PRIVATE = {"verification-docs", "chat-media"}
FILE_NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,199}\Z")


def invalid_path():
    return invalid("invalid_document_path", ARGUMENTS["invalid_document_path"])


@dataclass(frozen=True)
class ObjectKey:
    bucket: str
    key: str
    owner: str
    name: str

    @classmethod
    def parse(cls, bucket, key):
        parts = key.split("/")
        if bucket not in PREFIXES or len(parts) != 3 or parts[0] != PREFIXES[bucket] or not FILE_NAME.fullmatch(parts[2]):
            raise invalid_path()
        try:
            owner = str(UUID(parts[1]))
        except ValueError as error:
            raise invalid_path() from error
        if parts[1] != owner:
            raise invalid_path()
        return cls(bucket, key, owner, parts[2])

    @property
    def reference(self):
        return f"storage://{self.bucket}/{self.key}"


class Media:
    def __init__(self, client, database, public_bucket, private_bucket, cdn):
        self.client = client
        self.database = database
        self.public_bucket = public_bucket
        self.private_bucket = private_bucket
        self.cdn = cdn

    def bucket(self, obj):
        return self.private_bucket if obj.bucket in PRIVATE else self.public_bucket

    def presign(self, identity, bucket, path, content_type, size_bytes):
        obj = ObjectKey.parse(bucket, path)
        types, max_size = IMAGES, 5 * MIB
        if bucket == "verification-docs":
            types = {**IMAGES, "application/pdf": ("pdf",)}
            max_size = 20 * MIB
        elif bucket == "coach-gallery" and content_type in VIDEOS:
            types, max_size = VIDEOS, 50 * MIB
        if obj.name.lower().rpartition(".")[2] not in types.get(content_type, ()):
            raise invalid("invalid_media_type", "El tipo de archivo no está permitido.")
        if not 0 < size_bytes <= max_size:
            raise invalid("invalid_media_size", "El archivo está vacío o excede el tamaño permitido.")
        self.authorize_write(identity, obj, "media/presignAuth")
        url = self.client.generate_presigned_url(
            "put_object",
            Params={
                "Bucket": self.bucket(obj), "Key": obj.key, "ContentType": content_type, "ContentLength": size_bytes,
            },
            ExpiresIn=300, HttpMethod="PUT",
        )
        display = obj.reference if bucket in PRIVATE else f"{self.cdn}/{quote(obj.key, safe='/')}"
        return {"uploadUrl": url, "publicUrl": display}

    def authorize_write(self, identity, obj, operation):
        if obj.bucket == "coach-gallery":
            self.database.rpc(identity, operation, {"owner": obj.owner})
        else:
            if obj.owner != identity.sub:
                raise invalid_path()
            self.database.rpc(identity, "media/profileAuth", {})

    def delete(self, identity, path):
        bucket, _, key = path.partition("/")
        obj = ObjectKey.parse(bucket, key)
        self.authorize_write(identity, obj, "media/deleteAuth")
        self.client.delete_object(Bucket=self.bucket(obj), Key=obj.key)

    def resolve(self, identity, url):
        try:
            parsed = urlsplit(url)
        except ValueError as error:
            raise invalid_path() from error
        if parsed.scheme in ("http", "https") and parsed.hostname:
            return url
        if parsed.scheme != "storage" or parsed.query or parsed.fragment:
            raise invalid_path()
        obj = ObjectKey.parse(parsed.netloc, parsed.path.removeprefix("/"))
        if obj.bucket not in PRIVATE or obj.reference != url:
            raise invalid_path()
        if obj.bucket == "chat-media":
            allowed = self.database.rpc(identity, "media/readAuth", {"owner": obj.owner, "reference": obj.reference})
        else:
            self.database.rpc(identity, "media/profileAuth", {})
            allowed = obj.owner == identity.sub
        if not allowed:
            raise ApiError(403, "forbidden", "El archivo es privado.", "media_forbidden")
        return self.sign_get(obj)

    def sign_get(self, obj):
        return self.client.generate_presigned_url(
            "get_object", Params={"Bucket": self.bucket(obj), "Key": obj.key},
            ExpiresIn=60, HttpMethod="GET",
        )

    def sign_message(self, reference):
        prefix = "storage://chat-media/"
        if not reference.startswith(prefix):
            return None
        try:
            obj = ObjectKey.parse("chat-media", reference.removeprefix(prefix))
        except ApiError:
            return None
        # El SQL devolvió la fila después de verificar participación y bloqueos.
        return self.sign_get(obj)

    def delete_account_objects(self, actor, gallery_ids):
        public = [f"avatars/{actor}/", *(f"gallery/{coach}/" for coach in gallery_ids)]
        private = [f"verification/{actor}/", f"chat/{actor}/"]
        paginator = self.client.get_paginator("list_objects_v2")
        for bucket, prefixes in ((self.public_bucket, public), (self.private_bucket, private)):
            for prefix in prefixes:
                for page in paginator.paginate(Bucket=bucket, Prefix=prefix):
                    objects = [{"Key": item["Key"]} for item in page.get("Contents", [])]
                    if objects:
                        result = self.client.delete_objects(Bucket=bucket, Delete={"Objects": objects, "Quiet": True})
                        if result.get("Errors"):
                            raise RuntimeError("Error al eliminar objetos de la cuenta")

    def remove_late_upload(self, bucket, key):
        prefix = key.partition("/")[0]
        logical = next((name for name, value in PREFIXES.items() if value == prefix), None)
        try:
            obj = ObjectKey.parse(logical, key)
        except ApiError:
            return
        if bucket == self.bucket(obj) and self.database.deleted_media_owner(prefix, obj.owner):
            self.client.delete_object(Bucket=bucket, Key=key)
