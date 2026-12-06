from __future__ import annotations

import asyncio
import base64
import json
import time
from collections.abc import AsyncIterator, Callable
from datetime import timedelta
from pathlib import Path
from typing import Any, TypedDict

import httpx
from langgraph.graph import END, StateGraph
from sqlalchemy.orm import Session

from app.agent.memory_worker import campus_time, describe_memories, recall_memories
from app.api.settings import resolve_effective_llm_config
from app.core.config import UPLOAD_DIR, settings
from app.db.models import ChatMessage, Memory, User
from app.mcp_client.bridge import mcp_bridge

_POLICY_KEYWORDS: tuple[str, ...] = (
    "缓考",
    "休学",
    "复学",
    "转专业",
    "校规",
    "培养方案",
    "知识库",
    "学籍",
    "补考",
    "重修",
)
_PLAN_KEYWORDS: tuple[str, ...] = ("排进", "排程", "安排时间", "规划时间", "帮我排")
_VISION_MODEL_HINTS: tuple[str, ...] = (
    "vision",
    "-vl",
    "vl-",
    "gpt-4o",
    "4o",
    "glm-4v",
    "claude-3",
    "qwen-vl",
    "qwen2-vl",
    "qvq",
    "pixtral",
    "minicpm-v",
)


class AgentGraphState(TypedDict, total=False):
    prompt: str
    image_id: str | None
    messages: list[dict[str, Any]]
    tools: list[dict[str, Any]]
    step: int
    max_steps: int
    tool_events: list[dict[str, Any]]
    citations: list[dict[str, Any]]
    plan_proposal: dict[str, Any] | None
    final_answer: str
    model_name: str
    source: str
    error: str | None
    pending_tool_calls: list[dict[str, Any]]


def _is_vision_capable(model_name: str) -> bool:
    lowered = (model_name or "").lower()
    return any(hint in lowered for hint in _VISION_MODEL_HINTS)


def _build_system_prompt(user: User, memories: list[Memory]) -> str:
    now_str = campus_time().strftime("%Y-%m-%d %H:%M (UTC+8)")
    mem_lines = [
        f"- [{m.category}] {m.content}" + (f"（有效至 {m.expires_at:%Y-%m-%d %H:%M}）" if m.expires_at else "")
        for m in memories
    ]
    mem_block = "\n".join(mem_lines) if mem_lines else "- 暂无已记录偏好"
    return (
        f"你是面向华中农业大学在校生的个人校园生活智能体 LeoBuddy（狮搭）。\n"
        f"当前东八区时间：{now_str}。\n"
        f"当前用户：{user.username}（学号 {user.student_no}，{user.college or '华中农业大学'} {user.major_grade or ''}）。\n"
        f"已知用户长期记忆：\n{mem_block}\n"
        f"工具使用规范：\n"
        f"1. 询问学校规章制度、学籍管理、培养方案、缓考/休学/转专业/补考/重修等政策时，必须优先调用 `campus_rag_search` 检索校规与私有知识库后作答；\n"
        f"2. 要求将任务排进课表或规划学习时间时，必须依次调用 `extract_ddl_from_text` 和 `plan_study_schedule` 生成无冲突排程方案；\n"
        f"3. 查询实时校园数据（成绩、考试、课表、空闲教室、南湖跑/校园跑、寝室电量、图书馆藏书、校车、校园网等）时，优先调用对应的 `campus_*` 工具（或兼容校园查询工具）；\n"
        f"   根据实际查询结果回答。账号会话失效、连接失败或查询无记录时，直接报告该状态。\n"
        f"4. 当前个人偏好以有效记忆和用户本轮明确表达为准，历史消息里的偏好只作为历史信息。"
    )


async def _call_openai_compat(
    base_url: str,
    api_key: str,
    model_name: str,
    messages: list[dict[str, Any]],
    tools: list[dict[str, Any]] | None = None,
) -> dict[str, Any]:
    url = base_url.rstrip("/") + "/chat/completions"
    headers = {
        "Authorization": f"Bearer {api_key}",
        "Content-Type": "application/json",
    }
    payload: dict[str, Any] = {
        "model": model_name,
        "messages": messages,
        "temperature": 0.2,
    }
    if tools:
        payload["tools"] = tools
    async with httpx.AsyncClient(timeout=settings.llm_timeout_seconds) as client:
        resp = await client.post(url, headers=headers, json=payload)
        resp.raise_for_status()
        return resp.json()


def _format_rag_summary(res: dict[str, Any]) -> str:
    citations = res.get("citations") or []
    if not citations:
        return "**校规与知识库检索**：暂未命中高置信度条款，建议补充关键词或上传对应培养方案文档。"
    lines = [
        f"- **{c.get('doc_title', '参考文档')}**（{c.get('page_or_sec', '')}）：{c.get('snippet', '')}"
        for c in citations[:4]
    ]
    return "**校规与知识库检索结果**：\n" + "\n".join(lines)


def _format_plan_summary(title: str, plan: dict[str, Any]) -> str:
    blocks = plan.get("blocks") or []
    if not blocks:
        return f"**日程排程结果**：暂未为「{title}」找到足够空闲时间块。"
    lines = [
        f"- {b.get('sub_title', title)}：{b.get('start_time', '')} ~ {b.get('end_time', '')} @ {b.get('suggested_location', '自习室')}（{b.get('plan_reason', '')}）"
        for b in blocks
    ]
    header = f"**智能排程建议（已分配 {plan.get('allocated_minutes', 0)} 分钟）**"
    if plan.get("conflict_warning"):
        header += f"，存在 {plan.get('shortfall_minutes', 0)} 分钟缺口"
    return header + "：\n" + "\n".join(lines)


class LeoBuddyGraph:
    """基于 LangGraph StateGraph 的多步 ReAct 工具编排与结构化兜底引擎。"""

    @staticmethod
    def build_graph(
        reason_fn: Callable[[AgentGraphState], Any],
        tool_fn: Callable[[AgentGraphState], Any],
    ):
        def should_continue(state: AgentGraphState) -> str:
            if state.get("pending_tool_calls") and state.get("step", 0) < state.get("max_steps", 4):
                return "tool_exec"
            return END

        graph = StateGraph(AgentGraphState)
        graph.add_node("reason", reason_fn)
        graph.add_node("tool_exec", tool_fn)
        graph.set_entry_point("reason")
        graph.add_conditional_edges(
            "reason",
            should_continue,
            {"tool_exec": "tool_exec", END: END},
        )
        graph.add_edge("tool_exec", "reason")
        return graph.compile()

    @staticmethod
    def load_recent_history(db: Session, session_id: str | None, limit: int = 10, current_prompt: str = "") -> list[dict[str, str]]:
        """加载当前会话最近 N 条历史消息，实现自然多轮上下文追问。"""
        if not session_id:
            return []
        rows = (
            db.query(ChatMessage)
            .filter(ChatMessage.session_id == session_id)
            .order_by(ChatMessage.msg_id.desc())
            .limit(limit + 1)
            .all()
        )
        rows.reverse()
        # 若最后一条正是刚刚落库的本轮 user 消息，避免重复拼入
        if rows and rows[-1].role == "user" and current_prompt and rows[-1].content.strip() == current_prompt.strip():
            rows = rows[:-1]
        history: list[dict[str, str]] = []
        for m in rows[-limit:]:
            if m.role in ("user", "assistant") and m.content:
                history.append({"role": m.role, "content": m.content[:1500]})
        return history

    @staticmethod
    def load_image_data_url(image_id: str | None) -> str | None:
        if not image_id:
            return None
        safe_name = Path(image_id).name
        if not safe_name:
            return None
        img_path = UPLOAD_DIR / "images" / safe_name
        if not img_path.is_file():
            return None
        try:
            raw = img_path.read_bytes()
        except OSError:
            return None
        ext = img_path.suffix.lower().lstrip(".")
        mime_ext = "jpeg" if ext in {"jpg", "jpeg"} else (ext or "png")
        b64 = base64.b64encode(raw).decode("ascii")
        return f"data:image/{mime_ext};base64,{b64}"

    async def _run_local_fallback(
        self,
        prompt: str,
        user: User,
        db: Session,
        state: AgentGraphState,
        image_id: str | None,
        data_url: str | None,
    ) -> AgentGraphState:
        lower_p = prompt.lower()
        tool_events = list(state.get("tool_events") or [])
        executed_tools = {ev.get("tool") for ev in tool_events}
        citations = list(state.get("citations") or [])
        plan_proposal = state.get("plan_proposal")
        summary_parts: list[str] = []

        async def _invoke(tool_name: str, args: dict[str, Any]) -> dict[str, Any] | None:
            try:
                res = await mcp_bridge.call_tool(tool_name, args, user, db)
            except Exception as exc:
                res = {"error": str(exc)}
            ev: dict[str, Any] = {"tool": tool_name, "arguments": args}
            tool_events.append(ev)
            executed_tools.add(tool_name)
            return res if isinstance(res, dict) else {"data": res}

        if any(k in lower_p for k in ("成绩", "绩点", "gpa")) and "hzau_query_grades" not in executed_tools:
            res = await _invoke("hzau_query_grades", {})
            if res and "grades" in res:
                lines = [
                    f"- {g['course_name']}：{g['score']} 分（学分 {g['credit']}，绩点 {g['gpa']}）"
                    for g in res["grades"]
                ]
                summary_parts.append(
                    f"**成绩查询结果**（{res.get('academic_year', '')} 第{res.get('semester', '')}学期，加权绩点 `{res.get('weighted_gpa', '')}`）：\n"
                    + ("\n".join(lines) or "暂无成绩记录。")
                )
            elif res and res.get("error"):
                summary_parts.append(f"成绩查询暂不可用。{res['error']}")

        if any(k in lower_p for k in ("考试", "考场", "期末")) and "hzau_query_exams" not in executed_tools:
            res = await _invoke("hzau_query_exams", {})
            if res and "exams" in res:
                lines = [
                    f"- {e['course_name']}：{e['exam_time']} @ {e['location']}（座位 {e.get('seat_no') or '待定'}）"
                    for e in res["exams"]
                ]
                summary_parts.append("**考试安排**：\n" + ("\n".join(lines) or "暂无考试安排。"))
            elif res and res.get("error"):
                summary_parts.append(f"考试查询暂不可用。{res['error']}")

        if any(k in lower_p for k in ("南湖跑", "校园跑", "跑步", "体育", "里程")) and "hzau_query_campus_run" not in executed_tools:
            res = await _invoke("hzau_query_campus_run", {})
            if res and "completed_km" in res:
                summary_parts.append(
                    f"**本学期校园跑进度**：已完成 `{res['completed_km']} / {res['target_km']} km`"
                    f"（{res['progress_percent']}%，有效次数 {res['completed_runs']}/{res['target_runs']} 次，剩余 {res['remaining_km']} km）。"
                )
            elif res and res.get("data") is not None:
                summary_parts.append("**南湖跑**：\n" + str(res["data"]))
            elif res and res.get("error"):
                summary_parts.append(f"南湖跑查询暂不可用。{res['error']}")

        if any(k in lower_p for k in ("电费", "电量", "寝室")) and "hzau_query_dorm_power" not in executed_tools:
            res = await _invoke("hzau_query_dorm_power", {})
            if res and "remaining_kwh" in res:
                summary_parts.append(
                    f"**寝室电量**：{res['building']} {res['room']} 剩余 `{res['remaining_kwh']} kWh`（预计可用 {res['estimated_days']} 天）。"
                )
            elif res and res.get("data") is not None:
                summary_parts.append("**寝室电量**：\n" + str(res["data"]))
            elif res and res.get("error"):
                summary_parts.append(f"寝室电量暂不可查询。{res['error']}")

        if any(k in lower_p for k in ("图书", "借书", "馆藏")) and "hzau_search_library" not in executed_tools:
            res = await _invoke("hzau_search_library", {"keyword": prompt})
            if res and "books" in res:
                lines = [
                    f"- 《{b['title']}》（{b['call_no']} @ {b['location']}，可借 {b['available_copies']}/{b['total_copies']}）"
                    for b in res["books"]
                ]
                summary_parts.append("**图书馆馆藏检索**：\n" + ("\n".join(lines) if lines else "未命中相关馆藏"))

        if any(k in lower_p for k in ("教室", "自习")) and "hzau_query_empty_rooms" not in executed_tools:
            res = await _invoke("hzau_query_empty_rooms", {})
            if res and "rooms" in res:
                rooms_str = "、".join(r["room_name"] for r in res["rooms"])
                summary_parts.append(f"**推荐空闲教室**：{rooms_str or '暂无匹配教室'}。")

        is_plan_prompt = any(k in prompt for k in _PLAN_KEYWORDS)
        if (
            not is_plan_prompt
            and any(k in lower_p for k in ("课表", "上课", "课程"))
            and "hzau_query_courses" not in executed_tools
        ):
            res = await _invoke("hzau_query_courses", {})
            if res and "courses" in res:
                lines = [
                    f"- 周{c['day_of_week']} 第{c['section_start']}-{c['section_end']}节：{c['course_name']} @ {c['location']}"
                    for c in res["courses"]
                ]
                summary_parts.append(f"**本周课表（共 {res['count']} 门）**：\n" + ("\n".join(lines) if lines else "暂无课程记录"))

        if any(k in prompt for k in (*_POLICY_KEYWORDS, "知识库")) and not citations:
            rag_res = await _invoke(
                "campus_rag_search",
                {"query": prompt, "include_private": True, "top_k": 4},
            )
            if rag_res:
                citations = list(rag_res.get("citations") or [])
                summary_parts.append(_format_rag_summary(rag_res))

        if is_plan_prompt and plan_proposal is None:
            ddl_res = await _invoke("extract_ddl_from_text", {"raw_text": prompt})
            tasks = (ddl_res or {}).get("tasks") or []
            if tasks:
                task0 = tasks[0]
                plan_title = str(task0.get("title") or "学习任务")
                plan_deadline = str(task0.get("deadline") or "")
                plan_minutes = int(task0.get("estimated_minutes") or 120)
            else:
                plan_title = prompt[:40]
                plan_deadline = (
                    (campus_time() + timedelta(days=3))
                    .replace(hour=22, minute=0, second=0, microsecond=0)
                    .isoformat()
                )
                plan_minutes = 120

            plan_res = await _invoke(
                "plan_study_schedule",
                {
                    "title": plan_title,
                    "deadline": plan_deadline,
                    "estimated_minutes": plan_minutes,
                },
            )
            if plan_res and not plan_res.get("error"):
                plan_proposal = plan_res
                summary_parts.append(_format_plan_summary(plan_title, plan_res))

        if not summary_parts and any(word in prompt for word in ("记得", "记忆", "我常去", "我的偏好")):
            summary_parts.append(describe_memories(db, user.user_id, prompt))

        if data_url or image_id:
            img_label = Path(image_id).name if image_id else "附件图片"
            if not summary_parts:
                summary_parts.append(
                    f"已收到您上传的图片 `{img_label}`。当前处于本地工具降级模式（未接入多模态视觉模型），"
                    "若需识别图片中的课表或通知文字，请在设置中配置支持视觉的模型（`vlm_model`）后重试，或直接粘贴文字内容由我为您提取排程。"
                )

        if not summary_parts:
            summary_parts.append(
                "我是 LeoBuddy 校园智能体后端服务。你可以让我帮你查询**课表、成绩/GPA、考试安排、空闲教室、校园跑进度、寝室电量、图书馆藏书、校规知识库**，"
                "也可以把作业通知排进课表或在设置中配置自定义模型 API Key。"
            )

        state["tool_events"] = tool_events
        state["citations"] = citations
        state["plan_proposal"] = plan_proposal
        state["final_answer"] = "\n\n".join(summary_parts)
        state["model_name"] = state.get("model_name") or "local-rule-router"
        state["source"] = "local_fallback"
        return state

    async def _ensure_grounding(
        self,
        prompt: str,
        user: User,
        db: Session,
        state: AgentGraphState,
    ) -> AgentGraphState:
        tool_events = list(state.get("tool_events") or [])
        citations = list(state.get("citations") or [])
        plan_proposal = state.get("plan_proposal")

        if any(k in prompt for k in _POLICY_KEYWORDS) and not citations:
            args = {"query": prompt, "include_private": True, "top_k": 4}
            try:
                rag_res = await mcp_bridge.call_tool("campus_rag_search", args, user, db)
            except Exception:
                rag_res = {}
            tool_events.append({"tool": "campus_rag_search", "arguments": args})
            if isinstance(rag_res, dict) and rag_res.get("citations"):
                citations = list(rag_res["citations"])

        if any(k in prompt for k in _PLAN_KEYWORDS) and plan_proposal is None:
            ddl_args = {"raw_text": prompt}
            try:
                ddl_res = await mcp_bridge.call_tool("extract_ddl_from_text", ddl_args, user, db)
            except Exception:
                ddl_res = {}
            tool_events.append({"tool": "extract_ddl_from_text", "arguments": ddl_args})

            tasks = (ddl_res or {}).get("tasks") or [] if isinstance(ddl_res, dict) else []
            if tasks:
                task0 = tasks[0]
                plan_title = str(task0.get("title") or "学习任务")
                plan_deadline = str(task0.get("deadline") or "")
                plan_minutes = int(task0.get("estimated_minutes") or 120)
            else:
                plan_title = prompt[:40]
                plan_deadline = (
                    (campus_time() + timedelta(days=3))
                    .replace(hour=22, minute=0, second=0, microsecond=0)
                    .isoformat()
                )
                plan_minutes = 120

            plan_args = {
                "title": plan_title,
                "deadline": plan_deadline,
                "estimated_minutes": plan_minutes,
            }
            try:
                plan_res = await mcp_bridge.call_tool("plan_study_schedule", plan_args, user, db)
            except Exception:
                plan_res = None
            tool_events.append({"tool": "plan_study_schedule", "arguments": plan_args})
            if isinstance(plan_res, dict) and not plan_res.get("error"):
                plan_proposal = plan_res

        state["tool_events"] = tool_events
        state["citations"] = citations
        state["plan_proposal"] = plan_proposal
        return state

    async def run(
        self,
        prompt: str,
        user: User,
        db: Session,
        image_id: str | None = None,
        session_id: str | None = None,
        event_queue: asyncio.Queue[tuple[str, dict[str, Any]] | None] | None = None,
    ) -> AgentGraphState:
        async def _emit(event: str, payload: dict[str, Any]) -> None:
            if event_queue is not None:
                await event_queue.put((event, payload))

        memories = recall_memories(db, user.user_id, prompt)
        llm_cfg = resolve_effective_llm_config(user, db)
        data_url = self.load_image_data_url(image_id)
        history_msgs = self.load_recent_history(db, session_id=session_id, limit=10, current_prompt=prompt)

        vlm_model = str(llm_cfg.get("vlm_model") or "").strip()
        base_model = str(llm_cfg.get("model_name") or "")
        use_multimodal = bool(data_url and (vlm_model or _is_vision_capable(base_model)))
        active_model = vlm_model if (data_url and vlm_model) else base_model

        if use_multimodal and data_url:
            user_content: Any = [
                {"type": "text", "text": prompt},
                {"type": "image_url", "image_url": {"url": data_url}},
            ]
        elif data_url and image_id:
            user_content = f"{prompt}\n\n[附带图片：{Path(image_id).name}，当前模型未配置视觉识别，请结合文本内容作答]"
        elif image_id:
            user_content = f"{prompt}\n\n[图片附件 {Path(image_id).name} 未找到或已过期，请结合文本内容作答]"
        else:
            user_content = prompt

        system_prompt = _build_system_prompt(user, memories)
        tools = [tool for tool in mcp_bridge.list_tools() if tool["function"]["name"] != "upsert_user_memory"]
        available_tools = {tool["function"]["name"] for tool in tools}

        async def reason_node(state: AgentGraphState) -> dict[str, Any]:
            step = state.get("step", 0) + 1
            if not llm_cfg.get("api_key"):
                return {
                    "step": step,
                    "pending_tool_calls": [],
                    "model_name": "local-rule-router",
                    "source": "local_fallback",
                }

            messages = list(state.get("messages") or [])
            max_steps = state.get("max_steps", 4)
            try:
                data = await _call_openai_compat(
                    base_url=llm_cfg["base_url"],
                    api_key=llm_cfg["api_key"],
                    model_name=active_model,
                    messages=messages,
                    tools=state.get("tools") or tools,
                )
                choice = (data.get("choices") or [{}])[0]
                msg = choice.get("message") or {}
                tool_calls = msg.get("tool_calls") or []
                if tool_calls:
                    new_messages = [*messages, msg]
                    if step >= max_steps:
                        summary_data = await _call_openai_compat(
                            base_url=llm_cfg["base_url"],
                            api_key=llm_cfg["api_key"],
                            model_name=active_model,
                            messages=new_messages,
                            tools=None,
                        )
                        summary_msg = ((summary_data.get("choices") or [{}])[0]).get("message") or {}
                        return {
                            "messages": new_messages,
                            "pending_tool_calls": [],
                            "final_answer": summary_msg.get("content") or "",
                            "step": step,
                            "model_name": active_model,
                            "source": llm_cfg["source"],
                        }
                    return {
                        "messages": new_messages,
                        "pending_tool_calls": tool_calls,
                        "step": step,
                        "model_name": active_model,
                        "source": llm_cfg["source"],
                    }

                return {
                    "final_answer": msg.get("content") or "",
                    "pending_tool_calls": [],
                    "step": step,
                    "model_name": active_model,
                    "source": llm_cfg["source"],
                }
            except Exception as exc:
                err_text = f"模型网关调用异常，已自动切换本地工具降级模式: {exc}"
                await _emit("error", {"message": err_text})
                return {
                    "error": err_text,
                    "pending_tool_calls": [],
                    "step": step,
                    "source": "local_fallback",
                }

        async def tool_exec_node(state: AgentGraphState) -> dict[str, Any]:
            pending = state.get("pending_tool_calls") or []
            messages = list(state.get("messages") or [])
            tool_events = list(state.get("tool_events") or [])
            citations = list(state.get("citations") or [])
            plan_proposal = state.get("plan_proposal")

            for tc in pending:
                fn = tc.get("function") or {}
                t_name = str(fn.get("name") or "")
                raw_args = fn.get("arguments") or "{}"
                try:
                    parsed_args = json.loads(raw_args) if isinstance(raw_args, str) else (raw_args or {})
                except json.JSONDecodeError:
                    parsed_args = {}

                await _emit("tool_call", {"tool": t_name, "status": "running", "arguments": parsed_args})
                t0 = time.perf_counter()
                try:
                    if t_name not in available_tools:
                        raise ValueError("当前对话未提供这个工具")
                    t_res = await mcp_bridge.call_tool(t_name, parsed_args, user, db)
                except Exception as exc:
                    t_res = {"error": str(exc)}
                dur_ms = max(1, round((time.perf_counter() - t0) * 1000))
                await _emit(
                    "tool_call",
                    {"tool": t_name, "status": "completed", "arguments": parsed_args, "duration_ms": dur_ms},
                )

                ev: dict[str, Any] = {"tool": t_name, "arguments": parsed_args, "duration_ms": dur_ms}
                tool_events.append(ev)

                if t_name == "campus_rag_search" and isinstance(t_res, dict) and t_res.get("citations"):
                    citations = list(t_res.get("citations") or [])
                    await _emit("citations", {"citations": citations})
                if t_name == "plan_study_schedule" and isinstance(t_res, dict) and not t_res.get("error"):
                    plan_proposal = t_res
                    await _emit("plan_preview", plan_proposal)

                messages.append(
                    {
                        "role": "tool",
                        "tool_call_id": tc.get("id") or t_name,
                        "content": json.dumps(t_res, ensure_ascii=False),
                    }
                )

            return {
                "messages": messages,
                "tool_events": tool_events,
                "citations": citations,
                "plan_proposal": plan_proposal,
                "pending_tool_calls": [],
            }

        compiled = self.build_graph(reason_node, tool_exec_node)
        initial_messages: list[dict[str, Any]] = [
            {"role": "system", "content": system_prompt},
            *history_msgs,
            {"role": "user", "content": user_content},
        ]
        initial_state: AgentGraphState = {
            "prompt": prompt,
            "image_id": image_id,
            "messages": initial_messages,
            "tools": tools,
            "step": 0,
            "max_steps": 4,
            "tool_events": [],
            "citations": [],
            "plan_proposal": None,
            "final_answer": "",
            "model_name": active_model or "local-rule-router",
            "source": llm_cfg["source"] if llm_cfg.get("api_key") else "local_fallback",
            "error": None,
            "pending_tool_calls": [],
        }

        state: AgentGraphState = await compiled.ainvoke(initial_state)

        prev_tool_count = len(state.get("tool_events") or [])
        had_citations = bool(state.get("citations"))
        had_plan = bool(state.get("plan_proposal"))

        if state.get("error") or not llm_cfg.get("api_key") or not (state.get("final_answer") or "").strip():
            state = await self._run_local_fallback(
                prompt=prompt,
                user=user,
                db=db,
                state=state,
                image_id=image_id,
                data_url=data_url,
            )

        state = await self._ensure_grounding(prompt=prompt, user=user, db=db, state=state)

        # 将兜底或接地阶段补充执行的事件实时补推到队列
        if event_queue is not None:
            for extra_ev in (state.get("tool_events") or [])[prev_tool_count:]:
                t_name = str(extra_ev.get("tool") or "")
                t_args = extra_ev.get("arguments") or {}
                dur_ms = int(extra_ev.get("duration_ms") or 5)
                if t_name:
                    await _emit("tool_call", {"tool": t_name, "status": "running", "arguments": t_args})
                    await _emit("tool_call", {"tool": t_name, "status": "completed", "arguments": t_args, "duration_ms": dur_ms})
            if not had_citations and state.get("citations"):
                await _emit("citations", {"citations": state["citations"]})
            if not had_plan and state.get("plan_proposal"):
                await _emit("plan_preview", state["plan_proposal"])

        return state

    async def run_stream(
        self,
        prompt: str,
        user: User,
        db: Session,
        session_id: str | None = None,
        image_id: str | None = None,
    ) -> AsyncIterator[tuple[str, dict[str, Any]]]:
        """实时事件队列流式执行器：工具事件、引用胶囊、排程卡片在产生瞬间立即推送。"""
        queue: asyncio.Queue[tuple[str, dict[str, Any]] | None] = asyncio.Queue()
        result_holder: dict[str, Any] = {}

        async def _worker() -> None:
            try:
                result_holder["state"] = await self.run(
                    prompt=prompt,
                    user=user,
                    db=db,
                    image_id=image_id,
                    session_id=session_id,
                    event_queue=queue,
                )
            finally:
                await queue.put(None)

        task = asyncio.create_task(_worker())
        while True:
            item = await queue.get()
            if item is None:
                break
            yield item

        await task
        final_state: AgentGraphState = result_holder.get("state") or {}
        yield ("_final_state", dict(final_state))
