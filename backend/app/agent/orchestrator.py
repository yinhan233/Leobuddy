from __future__ import annotations

import json
import logging
from collections.abc import AsyncIterator
from typing import Any

from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.agent.graph import LeoBuddyGraph
from app.agent.memory_worker import handle_memory_command, run_implicit_memory_extraction
from app.db.models import ChatMessage, User

logger = logging.getLogger(__name__)


def _sse_frame(event: str, data: dict[str, Any]) -> str:
    return f"event: {event}\ndata: {json.dumps(data, ensure_ascii=False)}\n\n"


def _persist_assistant_message(
    db: Session,
    session_id: str | None,
    content: str,
    tool_trace: list[dict[str, Any]],
    citations: list[dict[str, Any]] | None = None,
) -> None:
    if not session_id or not content:
        return
    persisted_meta = list(citations) if citations else list(tool_trace)
    try:
        db.add(
            ChatMessage(
                session_id=session_id,
                role="assistant",
                content=content,
                citations_json=persisted_meta if persisted_meta else None,
            )
        )
        db.commit()
    except Exception:
        db.rollback()


async def stream_agent_reply(
    prompt: str,
    user: User,
    db: Session,
    session_id: str | None = None,
    image_id: str | None = None,
) -> AsyncIterator[str]:
    """
    实时事件队列 SSE 编排器：
    - 工具调用、引用胶囊、排程预览在执行瞬间实时推送，不再等到整轮结束才吐出；
    - 自动加载同一 session_id 最近 10 条历史消息，支持自然多轮追问。
    """
    state: dict[str, Any] = {}
    try:
        command = handle_memory_command(db, user.user_id, prompt)
    except SQLAlchemyError:
        db.rollback()
        logger.warning("Could not apply a chat memory command")
        command = ("这次记忆操作没有保存成功，请稍后重试。", [])
    if command is None:
        graph = LeoBuddyGraph()
        async for ev_name, payload in graph.run_stream(
            prompt=prompt, user=user, db=db, session_id=session_id, image_id=image_id,
        ):
            if ev_name == "_final_state":
                state = payload
                continue
            yield _sse_frame(ev_name, payload)
    else:
        state = {"final_answer": command[0], "source": "local_fallback", "model_name": "local-rule-router"}

    tool_trace: list[dict[str, Any]] = []
    for ev in state.get("tool_events") or []:
        t_name = str(ev.get("tool") or "")
        if not t_name:
            continue
        tool_trace.append(
            {
                "tool": t_name,
                "arguments": ev.get("arguments") or {},
                "duration_ms": int(ev.get("duration_ms") or 1),
            }
        )

    citations = state.get("citations") or []
    final_answer = str(state.get("final_answer") or "")
    if final_answer:
        chunk_size = 18
        for idx in range(0, len(final_answer), chunk_size):
            yield _sse_frame("token", {"text": final_answer[idx : idx + chunk_size]})

    updates = command[1] if command is not None else []
    if command is None:
        try:
            updates = run_implicit_memory_extraction(db, user.user_id, prompt)
        except SQLAlchemyError:
            db.rollback()
            logger.warning("Could not save automatically extracted memories")
    if updates:
        yield _sse_frame(
            "memory_updated",
            {
                "count": len(updates),
                "memory_id": updates[0]["memory_id"],
                "category": updates[0]["category"],
                "items": updates,
            },
        )

    _persist_assistant_message(db, session_id, final_answer, tool_trace, citations=citations)

    yield _sse_frame(
        "done",
        {
            "status": "ok",
            "model": state.get("model_name") or "",
            "source": state.get("source") or "local_fallback",
        },
    )
