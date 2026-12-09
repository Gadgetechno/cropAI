"""Cryptographic Google ID token verification via Google's public JWKS (RS256)."""

import json
import re
import time

import httpx
import jwt

GOOGLE_JWKS_URL = "https://www.googleapis.com/oauth2/v3/certs"
GOOGLE_ISSUERS = ("https://accounts.google.com", "accounts.google.com")

_jwks_cache: dict[str, object] = {"expires_at": 0.0, "keys": {}}


def _fetch_jwks() -> dict[str, object]:
    with httpx.Client(timeout=10.0) as client:
        resp = client.get(GOOGLE_JWKS_URL)
        resp.raise_for_status()
        data = resp.json()
        ttl = 3600.0
        cc = resp.headers.get("cache-control", "")
        m = re.search(r"max-age=(\d+)", cc)
        if m:
            ttl = max(60.0, float(m.group(1)))
    keys = {
        k["kid"]: jwt.algorithms.RSAAlgorithm.from_jwk(json.dumps(k))
        for k in data.get("keys", [])
        if k.get("kty") == "RSA" and k.get("kid")
    }
    _jwks_cache["keys"] = keys
    _jwks_cache["expires_at"] = time.monotonic() + ttl
    return keys


def _get_signing_key(kid: str):
    keys: dict[str, object] = _jwks_cache.get("keys", {})  # type: ignore[assignment]
    if time.monotonic() >= float(_jwks_cache.get("expires_at", 0.0)) or kid not in keys:
        keys = _fetch_jwks()
    key = keys.get(kid)
    if key is None:
        raise ValueError("Unknown Google signing key ID")
    return key


def verify_google_id_token(id_token: str, allowed_audiences: list[str]) -> dict:
    if not allowed_audiences:
        raise RuntimeError("Google sign-in is not configured (set CROPCARE_GOOGLE_CLIENT_IDS)")
    try:
        header = jwt.get_unverified_header(id_token)
    except jwt.PyJWTError as exc:
        raise ValueError("Invalid Google ID token header") from exc
    if header.get("alg") != "RS256" or not header.get("kid"):
        raise ValueError("Unsupported Google ID token algorithm or missing key ID")

    key = _get_signing_key(str(header["kid"]))
    try:
        claims = jwt.decode(
            id_token,
            key=key,
            algorithms=["RS256"],
            audience=allowed_audiences,
            options={"require": ["exp", "sub", "iss"]},
        )
    except jwt.PyJWTError as exc:
        raise ValueError(f"Google ID token verification failed: {exc}") from exc

    if claims.get("iss") not in GOOGLE_ISSUERS:
        raise ValueError("Invalid Google ID token issuer")
    if claims.get("email") and claims.get("email_verified") is not True:
        raise ValueError("Google account email is not verified")
    return claims
