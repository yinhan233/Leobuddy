from __future__ import annotations

import uuid
from pathlib import Path
from typing import Any

from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile
from fastapi.responses import StreamingResponse
from sqlalchemy.orm import Session

from app.agent.orchestrator import stream_agent_reply
from app.core.config import UPLOAD_DIR
from app.core.security import get_current_user
from app.db.database import get_db
from app.db.models import ChatMessage, ChatSession, User
from app.schemas.dto import ChatStreamRequest

router = APIRouter(prefix="/api/chat", tags=["Chat & SSE"])

ALLOWED_IMG_EXTS = {".png", ".jpg", ".jpeg", ".webp"}
MAX_IMG_BYTES = 10 * 1024 * 1024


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
