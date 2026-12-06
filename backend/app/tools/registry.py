from __future__ import annotations

import inspect
import uuid
from collections.abc import Awaitable, Callable
from dataclasses import dataclass
from datetime import datetime
from typing import Any

from sqlalchemy.orm import Session

from app.db.models import Course, DDLTask, Memory, User
from app.services.hzau.campus_run import campus_run_provider
from app.services.hzau.client import query_empty_rooms, query_exams, query_grades
from app.services.hzau.extensions import query_dorm_power, search_library

ToolHandler = Callable[[dict[str, Any], User, Session], Awaitable[dict[str, Any]] | dict[str, Any]]


@dataclass(slots=True)
class RegisteredTool:
    """已注册校园/个人工具定义。"""

    name: str
    category: str
    description: str
    parameters: dict[str, Any]
    handler: ToolHandler

    def to_openai_schema(self) -> dict[str, Any]:
        return {
            "type": "function",
            "function": {
                "name": self.name,
                "description": self.description,
                "parameters": self.parameters,
            },
        }


class ToolRegistry:
    """可插拔工具注册中心：统一管理 OpenAI Function Calling Schema 导出与安全调用。"""

    def __init__(self) -> None:
        self._tools: dict[str, RegisteredTool] = {}

    def register(
        self,
        name: str,
        category: str,
        description: str,
        parameters: dict[str, Any],
        handler: ToolHandler,
    ) -> None:
        clean_name = name.strip()
        if not clean_name:
            raise ValueError("工具名称不能为空")
        self._tools[clean_name] = RegisteredTool(
            name=clean_name,
            category=category.strip().lower(),
            description=description,
            parameters=parameters,
            handler=handler,
        )

    def list_schemas(self, category: str | None = None) -> list[dict[str, Any]]:
        normalized = category.strip().lower() if category else ""
        return [
            tool.to_openai_schema()
            for tool in self._tools.values()
            if not normalized or normalized == "all" or tool.category == normalized
        ]

    def list_tool_names(self, category: str | None = None) -> list[str]:
        normalized = category.strip().lower() if category else ""
        return [
            tool.name
            for tool in self._tools.values()
            if not normalized or normalized == "all" or tool.category == normalized
        ]

    async def invoke(
        self,
        tool_name: str,
        arguments: dict[str, Any],
        user: User,
        db: Session,
    ) -> dict[str, Any]:
        tool = self._tools.get(tool_name)
        if not tool:
            raise ValueError(f"未知的工具名称: {tool_name}")
        result = tool.handler(arguments or {}, user, db)
        if inspect.isawaitable(result):
            return await result
        return result


def _course_matches_week(week_type: str, week_no: int) -> bool:
    wt = (week_type or "ALL").upper()
    if wt == "ODD":
        return week_no % 2 == 1
    if wt == "EVEN":
        return week_no % 2 == 0
    return True


async def _handle_query_courses(arguments: dict[str, Any], user: User, db: Session) -> dict[str, Any]:
    week_no = int(arguments.get("week_no", 14))
    rows = (
        db.query(Course)
        .filter(
            Course.user_id == user.user_id,
            Course.start_week <= week_no,
            Course.end_week >= week_no,
        )
        .order_by(Course.day_of_week, Course.section_start)
        .all()
    )
    filtered = [c for c in rows if _course_matches_week(c.week_type, week_no)]
    return {
        "week_no": week_no,
        "count": len(filtered),
        "courses": [
            {
                "course_id": c.course_id,
                "course_name": c.course_name,
                "teacher": c.teacher,
                "location": c.location,
                "day_of_week": c.day_of_week,
                "section_start": c.section_start,
                "section_end": c.section_end,
                "week_type": c.week_type,
            }
            for c in filtered
        ],
    }


async def _handle_query_grades(arguments: dict[str, Any], user: User, db: Session) -> dict[str, Any]:
    res = await query_grades(
        session_id=str(arguments.get("session_id", "")),
        xnm=str(arguments.get("xnm", "")),
        xqm=str(arguments.get("xqm", "")),
    )
    return res.model_dump()


async def _handle_query_exams(arguments: dict[str, Any], user: User, db: Session) -> dict[str, Any]:
    res = await query_exams(
        session_id=str(arguments.get("session_id", "")),
        xnm=str(arguments.get("xnm", "")),
        xqm=str(arguments.get("xqm", "")),
    )
    return res.model_dump()


async def _handle_query_empty_rooms(arguments: dict[str, Any], user: User, db: Session) -> dict[str, Any]:
    res = await query_empty_rooms(
        session_id=str(arguments.get("session_id", "")),
        day_of_week=int(arguments.get("day_of_week", 1)),
        section=str(arguments.get("section", "9-10")),
        building=str(arguments.get("building", "")),
    )
    return res.model_dump()


async def _handle_query_campus_run(arguments: dict[str, Any], user: User, db: Session) -> dict[str, Any]:
    res = await campus_run_provider.fetch_summary(
        student_no=user.student_no,
        semester=str(arguments.get("semester", "2026-2027-1")),
    )
    return res.model_dump()


async def _handle_query_dorm_power(arguments: dict[str, Any], user: User, db: Session) -> dict[str, Any]:
    res = await query_dorm_power(
        building=str(arguments.get("building", "荟园6栋")),
        floor=str(arguments.get("floor", "3层")),
        room=str(arguments.get("room", "312")),
    )
    return res.model_dump()


async def _handle_search_library(arguments: dict[str, Any], user: User, db: Session) -> dict[str, Any]:
    keyword = str(arguments.get("keyword", "")).strip()
    if not keyword:
        raise ValueError("检索关键词 keyword 不能为空")
    res = await search_library(
        keyword=keyword,
        search_type=str(arguments.get("search_type", "title")),
        page=int(arguments.get("page", 1)),
    )
    return res.model_dump()


async def _handle_query_user_memories(arguments: dict[str, Any], user: User, db: Session) -> dict[str, Any]:
    category = str(arguments.get("category", "ALL")).upper()
    keyword = str(arguments.get("keyword", "")).strip()
    q = db.query(Memory).filter(Memory.user_id == user.user_id)
    if category != "ALL":
        q = q.filter(Memory.category == category)
    if keyword:
        q = q.filter(Memory.content.contains(keyword))
    mems = q.order_by(Memory.updated_at.desc()).all()
    return {
        "memories": [
            {
                "memory_id": m.memory_id,
                "category": m.category,
                "content": m.content,
                "source_type": m.source_type,
            }
            for m in mems
        ]
    }


async def _handle_upsert_user_memory(arguments: dict[str, Any], user: User, db: Session) -> dict[str, Any]:
    from app.agent.memory_worker import upsert_memory_with_dedup

    return upsert_memory_with_dedup(
        db=db,
        user_id=user.user_id,
        category=str(arguments.get("category", "HABIT")),
        content=str(arguments.get("content", "")),
        source_type=str(arguments.get("source_type", "EXPLICIT")),
    )


async def _handle_campus_rag_search(arguments: dict[str, Any], user: User, db: Session) -> dict[str, Any]:
    from app.services.kb_search import search_dual_layer_kb

    return search_dual_layer_kb(
        user_id=user.user_id,
        query=str(arguments.get("query", "")),
        db=db,
        include_private=bool(arguments.get("include_private", True)),
        top_k=int(arguments.get("top_k", 4)),
    )


async def _handle_extract_ddl_from_text(arguments: dict[str, Any], user: User, db: Session) -> dict[str, Any]:
    from app.services.scheduler import extract_ddl_from_text

    return extract_ddl_from_text(raw_text=str(arguments.get("raw_text", "")))


async def _handle_plan_study_schedule(arguments: dict[str, Any], user: User, db: Session) -> dict[str, Any]:
    from app.db.models import StudyTimeBlock
    from app.services.scheduler import generate_study_plan

    title = str(arguments.get("title", "学习任务")).strip()
    deadline = datetime.fromisoformat(str(arguments["deadline"]))
    estimated_minutes = int(arguments.get("estimated_minutes", 120))
    courses = db.query(Course).filter(Course.user_id == user.user_id).all()
    existing_blocks = db.query(StudyTimeBlock).filter(StudyTimeBlock.user_id == user.user_id).all()
    memories = db.query(Memory).filter(Memory.user_id == user.user_id).all()
    return generate_study_plan(
        title=title,
        deadline=deadline,
        estimated_minutes=estimated_minutes,
        courses=courses,
        existing_blocks=existing_blocks,
        memories=memories,
    )


async def _handle_list_ddl_tasks(arguments: dict[str, Any], user: User, db: Session) -> dict[str, Any]:
    status_filter = str(arguments.get("status", "ALL")).upper()
    q = db.query(DDLTask).filter(DDLTask.user_id == user.user_id)
    if status_filter != "ALL":
        q = q.filter(DDLTask.status == status_filter)
    tasks = q.order_by(DDLTask.deadline.asc()).all()
    return {
        "tasks": [
            {
                "task_id": t.task_id,
                "title": t.title,
                "course_name": t.course_name,
                "deadline": t.deadline.isoformat(),
                "estimated_minutes": t.estimated_minutes,
                "priority": t.priority,
                "status": t.status,
            }
            for t in tasks
        ]
    }


async def _handle_create_ddl_task(arguments: dict[str, Any], user: User, db: Session) -> dict[str, Any]:
    title = str(arguments.get("title", "")).strip()
    deadline_raw = str(arguments.get("deadline", "")).strip()
    if not title or not deadline_raw:
        raise ValueError("title 与 deadline 均为必填参数")
    task = DDLTask(
        user_id=user.user_id,
        title=title,
        course_name=arguments.get("course_name"),
        deadline=datetime.fromisoformat(deadline_raw),
        estimated_minutes=int(arguments.get("estimated_minutes", 60)),
        priority=str(arguments.get("priority", "MEDIUM")).upper(),
        status="TODO",
        source_type="CHAT_TEXT",
    )
    db.add(task)
    db.commit()
    db.refresh(task)
    return {
        "task_id": task.task_id,
        "title": task.title,
        "deadline": task.deadline.isoformat(),
        "status": task.status,
    }


def build_default_registry() -> ToolRegistry:
    """构建并注册全套 11 个校园与个人效率标准工具。"""
    registry = ToolRegistry()

    registry.register(
        name="hzau_query_courses",
        category="academic",
        description="查询当前华农学生在指定教学周的课程表（1-12节）。",
        parameters={
            "type": "object",
            "properties": {
                "week_no": {"type": "integer", "description": "教学周次（1-20），默认 14", "default": 14},
            },
        },
        handler=_handle_query_courses,
    )
    registry.register(
        name="hzau_query_grades",
        category="academic",
        description="查询华农本研一体化平台的学期课程成绩与加权绩点（GPA）。",
        parameters={
            "type": "object",
            "properties": {
                "session_id": {"type": "string", "description": "可选：CAS 登录后的会话 ID"},
                "xnm": {"type": "string", "description": "学年，如 2025"},
                "xqm": {"type": "string", "description": "学期代码（3=秋，12=春）"},
            },
        },
        handler=_handle_query_grades,
    )
    registry.register(
        name="hzau_query_exams",
        category="academic",
        description="查询华农学期考试时间、考场地点与座位号安排。",
        parameters={
            "type": "object",
            "properties": {
                "session_id": {"type": "string", "description": "可选：CAS 登录后的会话 ID"},
                "xnm": {"type": "string", "description": "学年"},
                "xqm": {"type": "string", "description": "学期代码"},
            },
        },
        handler=_handle_query_exams,
    )
    registry.register(
        name="hzau_query_empty_rooms",
        category="academic",
        description="查询华农指定星期、节次和教学楼的空闲自习教室。",
        parameters={
            "type": "object",
            "properties": {
                "session_id": {"type": "string", "description": "可选：CAS 登录后的会话 ID"},
                "day_of_week": {"type": "integer", "description": "星期几（1-7）", "default": 1},
                "section": {"type": "string", "description": "节次，如 9-10", "default": "9-10"},
                "building": {"type": "string", "description": "教学楼关键词，如 三综、四综、逸夫楼", "default": ""},
            },
        },
        handler=_handle_query_empty_rooms,
    )
    registry.register(
        name="hzau_query_campus_run",
        category="life",
        description="查询华农本学期校园跑完成进度、已跑里程、剩余次数与近期跑步记录。",
        parameters={
            "type": "object",
            "properties": {
                "semester": {"type": "string", "description": "学期标识，如 2026-2027-1", "default": "2026-2027-1"},
            },
        },
        handler=_handle_query_campus_run,
    )
    registry.register(
        name="hzau_query_dorm_power",
        category="life",
        description="查询华农学生寝室当前剩余电量、预计可用天数与低电预警状态。",
        parameters={
            "type": "object",
            "properties": {
                "building": {"type": "string", "description": "宿舍楼栋名称，如 荟园6栋、博园3栋", "default": "荟园6栋"},
                "floor": {"type": "string", "description": "楼层，如 3层", "default": "3层"},
                "room": {"type": "string", "description": "寝室号，如 312", "default": "312"},
            },
        },
        handler=_handle_query_dorm_power,
    )
    registry.register(
        name="hzau_search_library",
        category="library",
        description="检索华农图书馆馆藏书目、索书号、馆藏位置及可借复本数。",
        parameters={
            "type": "object",
            "properties": {
                "keyword": {"type": "string", "description": "检索关键词（书名、作者或 ISBN）"},
                "search_type": {
                    "type": "string",
                    "enum": ["title", "author", "isbn", "call_no", "all"],
                    "description": "检索字段类型",
                    "default": "title",
                },
                "page": {"type": "integer", "description": "页码（从 1 开始）", "default": 1},
            },
            "required": ["keyword"],
        },
        handler=_handle_search_library,
    )
    registry.register(
        name="query_user_memories",
        category="personal",
        description="按分类或关键词检索用户的个人长期记忆（基础画像、学习习惯、近期目标）。",
        parameters={
            "type": "object",
            "properties": {
                "category": {"type": "string", "enum": ["ALL", "PROFILE", "HABIT", "GOAL"], "default": "ALL"},
                "keyword": {"type": "string", "default": ""},
            },
        },
        handler=_handle_query_user_memories,
    )
    registry.register(
        name="upsert_user_memory",
        category="personal",
        description="写入或更新一条用户个人长期记忆（自动按同分类去重）。",
        parameters={
            "type": "object",
            "properties": {
                "category": {"type": "string", "enum": ["PROFILE", "HABIT", "GOAL"], "default": "HABIT"},
                "content": {"type": "string", "description": "记忆内容（1-200字）"},
                "source_type": {"type": "string", "enum": ["EXPLICIT", "IMPLICIT", "MANUAL"], "default": "EXPLICIT"},
            },
            "required": ["content"],
        },
        handler=_handle_upsert_user_memory,
    )
    registry.register(
        name="list_ddl_tasks",
        category="personal",
        description="获取当前用户的待办 DDL 任务列表。",
        parameters={
            "type": "object",
            "properties": {
                "status": {"type": "string", "enum": ["ALL", "TODO", "SCHEDULED", "DONE", "OVERDUE"], "default": "ALL"},
            },
        },
        handler=_handle_list_ddl_tasks,
    )
    registry.register(
        name="create_ddl_task",
        category="personal",
        description="创建一条新的校园待办 DDL 任务。",
        parameters={
            "type": "object",
            "properties": {
                "title": {"type": "string", "description": "任务标题"},
                "course_name": {"type": "string", "description": "关联课程"},
                "deadline": {"type": "string", "description": "ISO 格式截止时间，如 2026-12-10T22:00:00"},
                "estimated_minutes": {"type": "integer", "default": 60},
                "priority": {"type": "string", "enum": ["HIGH", "MEDIUM", "LOW"], "default": "MEDIUM"},
            },
            "required": ["title", "deadline"],
        },
        handler=_handle_create_ddl_task,
    )
    registry.register(
        name="campus_rag_search",
        category="personal",
        description="双层检索华农公共校规知识库与当前用户私有文档库（带防幻觉低分拦截与原文溯源）。",
        parameters={
            "type": "object",
            "properties": {
                "query": {"type": "string", "description": "查询问题或政策关键词"},
                "include_private": {"type": "boolean", "default": True},
                "top_k": {"type": "integer", "default": 4},
            },
            "required": ["query"],
        },
        handler=_handle_campus_rag_search,
    )
    registry.register(
        name="extract_ddl_from_text",
        category="personal",
        description="从课程群通知或自然语言文本中自动结构化提取 DDL 标题、截止时间、预估耗时与优先级。",
        parameters={
            "type": "object",
            "properties": {
                "raw_text": {"type": "string", "description": "原始通知文本"},
            },
            "required": ["raw_text"],
        },
        handler=_handle_extract_ddl_from_text,
    )
    registry.register(
        name="plan_study_schedule",
        category="personal",
        description="结合华农 1-12 节周课表与用户个人作息/自习地点记忆，生成 0 冲突学习时间块排程方案。",
        parameters={
            "type": "object",
            "properties": {
                "title": {"type": "string", "description": "任务名称"},
                "deadline": {"type": "string", "description": "ISO 格式截止时间"},
                "estimated_minutes": {"type": "integer", "default": 120},
            },
            "required": ["title", "deadline"],
        },
        handler=_handle_plan_study_schedule,
    )

    return registry


tool_registry: ToolRegistry = build_default_registry()
