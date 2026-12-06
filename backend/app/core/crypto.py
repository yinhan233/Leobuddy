from __future__ import annotations

import base64
import hashlib

from cryptography.fernet import Fernet, InvalidToken

from app.core.config import settings


def _get_fernet() -> Fernet:
    # 由应用密钥稳定派生 32 字节 Fernet 密钥，避免明文落库用户 API Key
    digest = hashlib.sha256(settings.jwt_secret_key.encode("utf-8")).digest()
    key = base64.urlsafe_b64encode(digest)
    return Fernet(key)


def encrypt_secret(plaintext: str) -> str:
    if not plaintext:
        return ""
    return _get_fernet().encrypt(plaintext.encode("utf-8")).decode("ascii")


def decrypt_secret(ciphertext: str) -> str:
    if not ciphertext:
        return ""
    try:
        return _get_fernet().decrypt(ciphertext.encode("ascii")).decode("utf-8")
    except InvalidToken:
        return ""


def mask_api_key(api_key: str) -> str:
    raw = (api_key or "").strip()
    if not raw:
        return ""
    if len(raw) <= 8:
        return raw[:2] + "****"
    return f"{raw[:5]}****{raw[-4:]}"
