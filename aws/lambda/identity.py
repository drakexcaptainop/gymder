"""Identidad de API Gateway y validación del Bearer opcional para rutas públicas."""

import base64
from dataclasses import dataclass
import hashlib
import hmac
import json
import time
from urllib.request import urlopen
from uuid import UUID

from errors import ApiError, unauthenticated


@dataclass(frozen=True)
class Identity:
    sub: str
    name: str
    role: str
    username: str

    @classmethod
    def from_attributes(cls, attributes, username=""):
        sub = str(UUID(attributes["sub"]))
        name = attributes.get("name") or str(attributes.get("email", "")).partition("@")[0]
        return cls(sub, name or "Sin nombre", attributes.get("custom:role", "student"), username)

    @classmethod
    def from_claims(cls, claims):
        if claims.get("token_use") != "id" or not claims.get("cognito:username"):
            raise unauthenticated()
        try:
            return cls.from_attributes(claims, claims["cognito:username"])
        except (ValueError, TypeError, KeyError) as error:
            raise unauthenticated() from error


def decode_segment(segment):
    return base64.b64decode(segment + "=" * (-len(segment) % 4), altchars=b"-_", validate=True)


def verify_rs256(message, signature, key):
    # JWK RSA expresa el módulo y exponente como enteros sin signo.
    modulus = int.from_bytes(decode_segment(key["n"]), "big")
    exponent = int.from_bytes(decode_segment(key["e"]), "big")
    width = (modulus.bit_length() + 7) // 8
    value = int.from_bytes(signature, "big")
    if width < 256 or exponent < 3 or len(signature) != width or value >= modulus:
        return False
    actual = pow(value, exponent, modulus).to_bytes(width, "big")
    digest_info = bytes.fromhex("3031300d060960864801650304020105000420") + hashlib.sha256(message).digest()
    expected = b"\x00\x01" + b"\xff" * (width - len(digest_info) - 3) + b"\x00" + digest_info
    return hmac.compare_digest(actual, expected)


class PublicTokens:
    def __init__(self, issuer, audience, *, fetch=urlopen, now=time.time):
        self.issuer = issuer
        self.audience = audience
        self.fetch = fetch
        self.now = now
        self.keys = {}
        self.refresh_at = 0
        self.last_fetch = -60

    def find_key(self, kid):
        now = self.now()
        if now >= self.refresh_at or (kid not in self.keys and now - self.last_fetch >= 60):
            self.last_fetch = now
            try:
                with self.fetch(self.issuer + "/.well-known/jwks.json", timeout=3) as response:
                    jwks = json.loads(response.read(64 * 1024))
                self.keys = {key["kid"]: key for key in jwks["keys"] if
                             key["kty"] == "RSA" and key["alg"] == "RS256" and key["use"] == "sig"}
                self.refresh_at = now + 3600
            except (OSError, KeyError, TypeError, ValueError) as error:
                # Limita intentos repetidos de red mientras el emisor se recupera.
                if not self.keys:
                    self.refresh_at = now + 15
                raise ApiError(503, "internal", "No se pudo validar la sesión. Intenta nuevamente.", "jwks_unavailable") from error
        return self.keys.get(kid)

    def verify(self, token):
        try:
            header64, claims64, signature64 = token.split(".")
            header = json.loads(decode_segment(header64))
            claims = json.loads(decode_segment(claims64))
            now = self.now()
            if not isinstance(header, dict) or not isinstance(claims, dict):
                raise unauthenticated()
            if header.get("alg") != "RS256" or not isinstance(header.get("kid"), str):
                raise unauthenticated()
            if (claims.get("iss") != self.issuer or claims.get("aud") != self.audience
                    or claims["exp"] <= now or claims["iat"] > now or claims.get("nbf", 0) > now):
                raise unauthenticated()
            key = self.find_key(header["kid"])
            if not key or not verify_rs256(
                (header64 + "." + claims64).encode("ascii"), decode_segment(signature64), key
            ):
                raise unauthenticated()
            return Identity.from_claims(claims)
        except (KeyError, ValueError, TypeError, OverflowError) as error:
            raise unauthenticated() from error

    def from_event(self, event, public):
        claims = event.get("requestContext", {}).get("authorizer", {}).get("jwt", {}).get("claims")
        if claims:
            return Identity.from_claims(claims)
        if not public:
            raise unauthenticated()
        headers = {key.lower(): value for key, value in (event.get("headers") or {}).items()}
        authorization = headers.get("authorization")
        if authorization is None:
            return None
        scheme, _, token = authorization.partition(" ")
        if scheme.lower() != "bearer" or not token or len(token) > 8192:
            raise unauthenticated()
        return self.verify(token)
