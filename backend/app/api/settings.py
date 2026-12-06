from __future__ import annotations

import time
from typing import Any

import httpx
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.core.config import DEEPSEEK_BASE_URL, DEEPSEEK_MODEL, settings
from app.core.crypto import decrypt_secret, encrypt_secret, mask_api_key
from app.core.security import get_current_user, get_optional_user
from app.db.database import get_db
from app.db.models import User, UserLLMConfig
from app.services.llm_client import call_chat_completion, guest_deepseek_config, is_deepseek_api, model_error_message

router = APIRouter(prefix="/api/settings", tags=["User LLM Settings (BYOK)"])


class LLMSettingsUpdateRequest(BaseModel):
    provider_name: str = Field(default="deepseek", max_length=50)
    base_url: str = Field(default=DEEPSEEK_BASE_URL, min_length=8, max_length=255)
    model_name: str = Field(default=DEEPSEEK_MODEL, min_length=1, max_length=100)
    vlm_model: str | None = Field(default=None, max_length=100)
    api_key: str | None = Field(default=None, min_length=6, max_length=256)
    is_active: bool = True


class LLMSettingsTestRequest(BaseModel):
    base_url: str | None = None
    model_name: str | None = None
    api_key: str | None = None


def resolve_effective_llm_config(user: User, db: Session) -> dict[str, Any]:
    """解析当前用户生效的模型配置：用户自定义 BYOK > 环境变量默认 DeepSeek。"""
    cfg = (
        db.query(UserLLMConfig)
        .filter(UserLLMConfig.user_id == user.user_id, UserLLMConfig.is_active.is_(True))
        .first()
    )
    if cfg:
        decrypted = decrypt_secret(cfg.api_key_encrypted)
        if decrypted:
            return {
                "source": "user_byok",
                "provider_name": cfg.provider_name,
                "base_url": cfg.base_url.rstrip("/"),
                "model_name": cfg.model_name,
                "vlm_model": cfg.vlm_model,
                "api_key": decrypted,
            }
    return {
        "source": "system_default" if settings.llm_api_key else "local_fallback",
        "provider_name": "deepseek" if is_deepseek_api(settings.llm_base_url) else "openai_compat",
        "base_url": settings.llm_base_url.rstrip("/"),
        "model_name": settings.llm_model,
        "vlm_model": None,
        "api_key": settings.llm_api_key,
    }


@router.get("/llm")
def get_llm_settings(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    cfg = db.query(UserLLMConfig).filter(UserLLMConfig.user_id == user.user_id).first()
    if cfg:
        raw_key = decrypt_secret(cfg.api_key_encrypted)
        return {
            "configured_by_user": True,
            "is_active": cfg.is_active,
            "provider_name": cfg.provider_name,
            "base_url": cfg.base_url,
            "model_name": cfg.model_name,
            "vlm_model": cfg.vlm_model,
            "api_key_masked": mask_api_key(raw_key),
            "effective_source": resolve_effective_llm_config(user, db)["source"],
        }
    return {
        "configured_by_user": False,
        "is_active": False,
        "provider_name": "deepseek" if is_deepseek_api(settings.llm_base_url) else "openai_compat",
        "base_url": settings.llm_base_url,
        "model_name": settings.llm_model,
        "vlm_model": None,
        "api_key_masked": mask_api_key(settings.llm_api_key),
        "effective_source": "system_default" if settings.llm_api_key else "local_fallback",
    }


@router.put("/llm")
def save_llm_settings(
    req: LLMSettingsUpdateRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    cfg = db.query(UserLLMConfig).filter(UserLLMConfig.user_id == user.user_id).first()
    base_url = req.base_url.strip().rstrip("/")
    raw_key = (req.api_key or "").strip()
    if not raw_key and cfg and base_url == cfg.base_url:
        raw_key = decrypt_secret(cfg.api_key_encrypted)
    if len(raw_key) < 6:
        raise HTTPException(status_code=400, detail="请输入有效的 API Key。更换 API 地址时需重新填写。")
    encrypted = encrypt_secret(raw_key)
    if not cfg:
        cfg = UserLLMConfig(
            user_id=user.user_id,
            provider_name=req.provider_name.strip(),
            base_url=base_url,
            model_name=req.model_name.strip(),
            vlm_model=req.vlm_model.strip() if req.vlm_model else None,
            api_key_encrypted=encrypted,
            is_active=req.is_active,
        )
        db.add(cfg)
    else:
        cfg.provider_name = req.provider_name.strip()
        cfg.base_url = base_url
        cfg.model_name = req.model_name.strip()
        cfg.vlm_model = req.vlm_model.strip() if req.vlm_model else None
        cfg.api_key_encrypted = encrypted
        cfg.is_active = req.is_active

    db.commit()
    return {
        "saved": True,
        "provider_name": cfg.provider_name,
        "base_url": cfg.base_url,
        "model_name": cfg.model_name,
        "api_key_masked": mask_api_key(raw_key),
        "is_active": cfg.is_active,
    }


@router.delete("/llm")
def delete_llm_settings(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    deleted = db.query(UserLLMConfig).filter(UserLLMConfig.user_id == user.user_id).delete()
    db.commit()
    return {"deleted": bool(deleted), "fallback_source": "system_default" if settings.llm_api_key else "local_fallback"}


@router.post("/llm/test")
async def test_llm_settings(
    req: LLMSettingsTestRequest = LLMSettingsTestRequest(),
    user: User | None = Depends(get_optional_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    """一键测试 OpenAI 兼容模型网关连通性与 API Key 有效性。"""
    api_key = (req.api_key or "").strip()
    if user is None:
        try:
            base_url, model_name, api_key = guest_deepseek_config(
                req.base_url, (req.model_name or DEEPSEEK_MODEL).strip(), api_key,
            )
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
    else:
        effective = resolve_effective_llm_config(user, db)
        base_url = (req.base_url or effective["base_url"]).strip().rstrip("/")
        model_name = (req.model_name or effective["model_name"]).strip()
        if not api_key:
            saved = db.query(UserLLMConfig).filter(UserLLMConfig.user_id == user.user_id).first()
            if req.base_url and saved and base_url == saved.base_url:
                api_key = decrypt_secret(saved.api_key_encrypted)
            elif not req.base_url:
                api_key = effective["api_key"]

    if not api_key:
        raise HTTPException(status_code=400, detail="请先填入有效的 API Key 再测试连通性")

    t0 = time.perf_counter()
    try:
        data = await call_chat_completion(
            base_url, api_key, model_name, [{"role": "user", "content": "请回复 OK"}],
            timeout=15.0, max_tokens=32,
        )
        reply = (((data.get("choices") or [{}])[0]).get("message") or {}).get("content")
        if isinstance(reply, str) and reply.strip():
            return {"ok": True, "status_code": 200, "latency_ms": round((time.perf_counter() - t0) * 1000),
                    "model": model_name, "reply_preview": reply.strip()[:60]}
        status = 502
    except httpx.HTTPStatusError as exc:
        status = exc.response.status_code
    except httpx.InvalidURL:
        return {"ok": False, "status_code": 0, "message": "模型 API 地址或后端代理配置无效。"}
    except httpx.TimeoutException:
        return {"ok": False, "status_code": 0, "message": "连接模型服务超时，请稍后重试。"}
    except (httpx.RequestError, ValueError, TypeError, AttributeError):
        status = 0
    return {"ok": False, "status_code": status, "latency_ms": round((time.perf_counter() - t0) * 1000),
            "message": model_error_message(status)}
