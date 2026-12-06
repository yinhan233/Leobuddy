from __future__ import annotations

import json
from collections.abc import AsyncIterator
from typing import Any

from sqlalchemy.orm import Session

from app.agent.graph import LeoBuddyGraph
from app.agent.memory_worker import run_implicit_memory_extraction
from app.db.models import ChatMessage, User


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
    graph = LeoBuddyGraph()
    state: dict[str, Any] = {}

    async for ev_name, payload in graph.run_stream(
        prompt=prompt,
        user=user,
        db=db,
        session_id=session_id,
        image_id=image_id,
    ):
        if ev_name == "_final_state":
            state = payload
            continue
        yield _sse_frame(ev_name, payload)

    tool_trace: list[dict[str, Any]] = []
    explicit_memory_events: list[dict[str, Any]] = []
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
        if t_name == "upsert_user_memory":
            explicit_memory_events.append(ev)

    citations = state.get("citations") or []
    final_answer = str(state.get("final_answer") or "")
    if final_answer:
        chunk_size = 18
        for idx in range(0, len(final_answer), chunk_size):
            yield _sse_frame("token", {"text": final_answer[idx : idx + chunk_size]})

    for mem_ev in explicit_memory_events:
        yield _sse_frame(
            "memory_updated",
            {
                "count": 1,
                "memory_id": mem_ev.get("memory_id"),
                "category": (mem_ev.get("arguments") or {}).get("category", "HABIT"),
            },
        )

    implicit_updates = run_implicit_memory_extraction(db, user.user_id, prompt)
    if implicit_updates:
        yield _sse_frame(
            "memory_updated",
            {
                "count": len(implicit_updates),
                "category": implicit_updates[0].get("category", "PROFILE"),
                "items": implicit_updates,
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
