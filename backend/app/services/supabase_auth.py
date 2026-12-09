"""Supabase access token verification via Supabase Auth `/auth/v1/user`."""

import httpx


def verify_supabase_access_token(
    access_token: str,
    supabase_url: str,
    publishable_key: str,
) -> dict:
    base = supabase_url.strip().rstrip("/")
    if not base or not publishable_key.strip():
        raise RuntimeError(
            "Supabase auth is not configured on the server "
            "(set CROPCARE_SUPABASE_URL and CROPCARE_SUPABASE_PUBLISHABLE_KEY)."
        )
    if not base.startswith("https://"):
        raise RuntimeError("CROPCARE_SUPABASE_URL must use HTTPS.")

    with httpx.Client(timeout=10.0) as client:
        resp = client.get(
            f"{base}/auth/v1/user",
            headers={
                "apikey": publishable_key.strip(),
                "Authorization": f"Bearer {access_token}",
            },
        )
    if resp.status_code != 200:
        raise ValueError("Invalid or expired Supabase session")

    data = resp.json()
    sub = data.get("id")
    if not isinstance(sub, str) or not sub.strip():
        raise ValueError("Supabase response missing user id")

    meta = data.get("user_metadata") if isinstance(data.get("user_metadata"), dict) else {}
    name = (
        meta.get("full_name")
        or meta.get("name")
        or meta.get("display_name")
        or (data.get("email", "").split("@")[0] if isinstance(data.get("email"), str) else "Farmer")
    )
    return {
        "sub": sub.strip(),
        "email": data.get("email"),
        "name": str(name).strip() or "Farmer",
    }
