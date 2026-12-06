from __future__ import annotations

import uuid
from pathlib import Path
from typing import Any, Literal

import httpx
from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile
from fastapi.responses import StreamingResponse
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.agent.orchestrator import stream_agent_reply
from app.core.config import DEEPSEEK_MODEL, UPLOAD_DIR
from app.core.security import get_current_user
from app.db.database import get_db
from app.db.models import ChatMessage, ChatSession, User
from app.schemas.dto import ChatStreamRequest
from app.services.llm_client import call_chat_completion, guest_deepseek_config, model_error_message

router = APIRouter(prefix="/api/chat", tags=["Chat & SSE"])

ALLOWED_IMG_EXTS = {".png", ".jpg", ".jpeg", ".webp"}
MAX_IMG_BYTES = 10 * 1024 * 1024


class DemoChatMessage(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(min_length=1, max_length=4000)


class DemoChatRequest(BaseModel):
    api_key: str = Field(repr=False)
    model_name: str = DEEPSEEK_MODEL
    prompt: str = Field(min_length=1, max_length=4000)
    history: list[DemoChatMessage] = Field(default_factory=list, max_length=10)


@router.post("/demo")
async def demo_chat(req: DemoChatRequest) -> dict[str, str]:
    try:
        gateway, model, key = guest_deepseek_config(None, req.model_name, req.api_key.strip())
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc

    messages = [
        {"role": "system", "content": (
            "你是 LeoBuddy 狮搭的校园助手，当前为演示模式。可以帮助解释问题和整理用户输入。"
            "当前无法查询本人校园数据或执行后台操作。需要查询个人记录时，引导用户登录校园账号。"
            "校规以校方公布的文件为准，避免编造条文、来源或个人记录。"
        )},
        *(message.model_dump() for message in req.history),
        {"role": "user", "content": req.prompt},
    ]
    try:
        data = await call_chat_completion(gateway, key, model, messages, max_tokens=1500)
        reply = data["choices"][0]["message"]["content"]
        if isinstance(reply, str) and reply.strip():
            return {"reply": reply.strip(), "model": model}
    except httpx.HTTPStatusError as exc:
        provider_status = exc.response.status_code
        # Reserve HTTP 401 for app authentication. This request uses a model key.
        status = 400 if provider_status in {400, 401, 402, 403, 404} else 502
        raise HTTPException(status_code=status, detail=model_error_message(provider_status)) from exc
    except httpx.InvalidURL as exc:
        raise HTTPException(status_code=502, detail="后端代理配置无效。") from exc
    except (httpx.RequestError, ValueError, TypeError, KeyError, IndexError):
        pass
    raise HTTPException(status_code=502, detail="暂时未收到 DeepSeek 的回复，请稍后重试。")


@router.post("/stream")
async def chat_stream(
    req: ChatStreamRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> StreamingResponse:
    session_id = req.session_id or str(uuid.uuid4())
    session = db.query(ChatSession).filter(ChatSession.session_id == session_id, ChatSession.user_id == user.user_id).first()
    if not session:
        session = ChatSession(
            session_id=session_id,
            user_id=user.user_id,
            title=req.prompt[:24],
        )
        db.add(session)
        db.flush()

    db.add(
        ChatMessage(
            session_id=session.session_id,
            role="user",
            content=req.prompt,
            image_path=req.image_id,
        )
    )
    db.commit()

    return StreamingResponse(
        stream_agent_reply(
            prompt=req.prompt,
            user=user,
            db=db,
            session_id=session.session_id,
            image_id=req.image_id,
        ),
        media_type="text/event-stream; charset=utf-8",
        headers={
            "Cache-Control": "no-cache",
            "X-Accel-Buffering": "no",
            "X-Session-Id": session.session_id,
        },
    )


@router.get("/sessions/{session_id}/messages")
def get_session_messages(
    session_id: str,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    session = (
        db.query(ChatSession)
        .filter(ChatSession.session_id == session_id, ChatSession.user_id == user.user_id)
        .first()
    )
    if not session:
        raise HTTPException(status_code=404, detail="对话会话不存在")
    msgs = (
        db.query(ChatMessage)
        .filter(ChatMessage.session_id == session.session_id)
        .order_by(ChatMessage.msg_id.asc())
        .all()
    )
    return {
        "session_id": session.session_id,
        "title": session.title,
        "messages": [
            {
                "msg_id": m.msg_id,
                "role": m.role,
                "content": m.content,
                "image_path": m.image_path,
                "citations": m.citations_json or [],
                "created_at": m.created_at.isoformat(),
            }
            for m in msgs
        ],
    }


@router.delete("/sessions/{session_id}")
def delete_session(
    session_id: str,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    session = (
        db.query(ChatSession)
        .filter(ChatSession.session_id == session_id, ChatSession.user_id == user.user_id)
        .first()
    )
    if not session:
        raise HTTPException(status_code=404, detail="对话会话不存在")
    db.delete(session)
    db.commit()
    return {"deleted": True, "session_id": session_id}


@router.get("/sessions")
def list_sessions(
    limit: int = Query(default=20, ge=1, le=100),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    rows = (
        db.query(ChatSession)
        .filter(ChatSession.user_id == user.user_id)
        .order_by(ChatSession.updated_at.desc())
        .limit(limit)
        .all()
    )
    return {
        "sessions": [
            {
                "session_id": s.session_id,
                "title": s.title,
                "updated_at": s.updated_at.isoformat(),
            }
            for s in rows
        ]
    }


@router.post("/upload-image")
async def upload_chat_image(
    image: UploadFile = File(...),
    user: User = Depends(get_current_user),
) -> dict[str, str]:
    filename = Path(image.filename or "image.png").name
    ext = Path(filename).suffix.lower()
    if ext not in ALLOWED_IMG_EXTS:
        raise HTTPException(status_code=400, detail="仅支持 PNG/JPG/WEBP 格式图片")

    content = await image.read()
    if len(content) > MAX_IMG_BYTES:
        raise HTTPException(status_code=400, detail="仅支持 10MB 以内的图片")

    image_id = f"img-{uuid.uuid4().hex[:12]}{ext}"
    img_dir = UPLOAD_DIR / "images"
    img_dir.mkdir(parents=True, exist_ok=True)
    (img_dir / image_id).write_bytes(content)
    return {"image_id": image_id}
