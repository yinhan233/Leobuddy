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
    智能体流式编排器：
    基于 LangGraph StateGraph（LeoBuddyGraph）执行工具调用、校规 RAG 溯源、
    排程预览生成与多模态输入解析，并按标准 SSE 协议逐帧推送至前端。
    """
    import time

    t_start = time.perf_counter()
    graph = LeoBuddyGraph()
    state = await graph.run(prompt=prompt, user=user, db=db, image_id=image_id)
    total_ms = max(1, round((time.perf_counter() - t_start) * 1000))

    if state.get("error"):
        yield _sse_frame("error", {"message": str(state["error"])})

    tool_trace: list[dict[str, Any]] = []
    explicit_memory_events: list[dict[str, Any]] = []
    raw_events = [ev for ev in (state.get("tool_events") or []) if ev.get("tool")]
    per_tool_ms = max(1, total_ms // max(1, len(raw_events)))
    for ev in raw_events:
        t_name = str(ev.get("tool") or "")
        t_args = ev.get("arguments") or {}
        dur_ms = int(ev.get("duration_ms") or per_tool_ms)
        yield _sse_frame("tool_call", {"tool": t_name, "status": "running", "arguments": t_args})
        yield _sse_frame(
            "tool_call",
            {"tool": t_name, "status": "completed", "arguments": t_args, "duration_ms": dur_ms},
        )
        tool_trace.append({"tool": t_name, "arguments": t_args, "duration_ms": dur_ms})
        if t_name == "upsert_user_memory":
            explicit_memory_events.append(ev)

    citations = state.get("citations") or []
    if citations:
        yield _sse_frame("citations", {"citations": citations})

    plan_proposal = state.get("plan_proposal")
    if plan_proposal:
        yield _sse_frame("plan_preview", plan_proposal)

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
