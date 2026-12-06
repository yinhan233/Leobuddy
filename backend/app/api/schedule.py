from __future__ import annotations

import re
import asyncio
from datetime import date, datetime, timedelta
from typing import Any
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel
from sqlalchemy.orm import Session

from app.agent.memory_worker import campus_time
from app.agent.memory_worker import active_memory_query, habit_key
from app.core.cache import hzau_session_cache, hzau_user_sessions
from app.core.config import settings
from app.core.security import get_current_user
from app.db.database import get_db
from app.db.models import Course, DDLTask, Memory, StudyTimeBlock, User
from app.schemas.dto import (
    DDLTaskCreateRequest,
    DDLTaskStatusPatch,
    PlanConfirmRequest,
    ScheduleSyncRequest,
)
from app.services.hzau.client import (
    DEFAULT_SECTION_END, DEFAULT_SECTION_START, PortalSessionExpired,
    fetch_portal_courses, get_mock_courses, portal_session_id,
)
from app.services.hzau.schedule_sync import write_synced_courses
from app.services.scheduler import check_block_conflicts, generate_study_plan

router = APIRouter(prefix="/api/schedule", tags=["Schedule & DDL"])

# HZAU academic calendar: https://bksy.hzau.edu.cn/info/1120/12624.htm
_SEMESTER_WEEK1_MONDAY = date(2026, 8, 31)
_CURRENT_SEMESTER = "2026-2027-1"
_CN_DAY_MAP = {"一": 1, "二": 2, "三": 3, "四": 4, "五": 5, "六": 6, "日": 7, "天": 7}


class StudyBlockPatchRequest(BaseModel):
    sub_title: str | None = None
    start_time: datetime | None = None
    end_time: datetime | None = None
    suggested_location: str | None = None
    block_status: str | None = None


def _extract_memory_avoidance_blocks(
    memories: list[Memory], week_start: date, section_start: dict[int, str],
) -> list[dict[str, Any]]:
    """从用户的 HABIT 记忆中提取周固定规避块（如“周三晚上社团例会”），供 Flutter 课表渲染浅灰虚线块。"""
    avoidances: list[dict[str, Any]] = []
    for m in memories:
        if m.category != "HABIT":
            continue
        text = m.content or ""
        if not (habit_key(text) or "").startswith("avoid:"):
            continue
        day_m = re.search(r"(?:每周|周|星期)([一二三四五六日天])", text)
        if not day_m:
            continue
        day_of_week = _CN_DAY_MAP[day_m.group(1)]
        if any(k in text for k in ("晚", "19:00", "9-10")):
            sec_s, sec_e = 9, 10
        elif any(k in text for k in ("下午", "14:00", "5-6")):
            sec_s, sec_e = 5, 6
        elif any(k in text for k in ("上午", "早", "1-2")):
            sec_s, sec_e = 1, 2
        else:
            sec_s, sec_e = 9, 10

        day = week_start + timedelta(days=day_of_week - 1)
        starts_at = datetime.combine(day, datetime.strptime(section_start[sec_s], "%H:%M").time())
        if m.expires_at and starts_at >= m.expires_at:
            continue

        label = "社团例会（记忆规避）" if "社团" in text or "例会" in text else (
            "实验室组会（记忆规避）" if "组会" in text else f"{text[:10]}（记忆规避）"
        )
        avoidances.append(
            {
                "title": label,
                "day_of_week": day_of_week,
                "section_start": sec_s,
                "section_end": sec_e,
                "source_memory_id": m.memory_id,
                "raw_memory": text,
            }
        )
    return avoidances


@router.get("/weekly")
def get_weekly_schedule(
    week_no: int | None = Query(default=None, ge=1, le=20),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    today = datetime.now(ZoneInfo("Asia/Shanghai")).date()
    current_week = max(1, min(20, (today - _SEMESTER_WEEK1_MONDAY).days // 7 + 1))
    week_no = week_no or current_week
    session_id = hzau_user_sessions.get(str(user.user_id))
    campus = hzau_session_cache.get(session_id, {}) if session_id else {}
    semester = campus.get("semester", _CURRENT_SEMESTER)
    courses = (
        db.query(Course)
        .filter(
            Course.user_id == user.user_id,
            Course.semester == semester,
            Course.start_week <= week_no,
            Course.end_week >= week_no,
            Course.week_type.in_(("ALL", "ODD" if week_no % 2 else "EVEN")),
        )
        .order_by(Course.day_of_week, Course.section_start)
        .all()
    )
    week_start = _SEMESTER_WEEK1_MONDAY + timedelta(days=(week_no - 1) * 7)
    week_end = week_start + timedelta(days=6)
    blocks = (
        db.query(StudyTimeBlock)
        .filter(
            StudyTimeBlock.user_id == user.user_id,
            StudyTimeBlock.start_time >= datetime.combine(week_start, datetime.min.time()),
            StudyTimeBlock.start_time < datetime.combine(week_end + timedelta(days=1), datetime.min.time()),
            StudyTimeBlock.block_status != "SKIPPED",
        )
        .order_by(StudyTimeBlock.start_time.asc())
        .all()
    )
    section_start = campus.get("section_start", DEFAULT_SECTION_START)
    section_end = campus.get("section_end", DEFAULT_SECTION_END)
    memories = active_memory_query(db, user.user_id).all()
    avoidances = _extract_memory_avoidance_blocks(memories, week_start, section_start)
    section_timings = [
        {"section": idx, "start_time": section_start[idx], "end_time": section_end[idx]}
        for idx in range(1, 13)
    ]

    candidate_blocks = [
        {"sub_title": b.sub_title, "start_time": b.start_time, "end_time": b.end_time}
        for b in blocks
        if b.block_status != "SKIPPED"
    ]
    course_conflicts = check_block_conflicts(candidate_blocks, courses, [])

    return {
        "week_no": week_no,
        "current_week_no": current_week,
        "week_start_date": week_start.isoformat(),
        "week_end_date": week_end.isoformat(),
        "section_timings": section_timings,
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
                "semester": c.semester,
            }
            for c in courses
        ],
        "study_blocks": [
            {
                "block_id": b.block_id,
                "task_id": b.task_id,
                "sub_title": b.sub_title,
                "start_time": b.start_time.isoformat(),
                "end_time": b.end_time.isoformat(),
                "suggested_location": b.suggested_location,
                "plan_reason": b.plan_reason,
                "block_status": b.block_status,
            }
            for b in blocks
        ],
        "avoidance_blocks": avoidances,
        "conflict_summary": {
            "has_conflict": len(course_conflicts) > 0,
            "conflict_count": len(course_conflicts),
            "message": (
                f"检测到 {len(course_conflicts)} 处排程冲突，请调整时段"
                if course_conflicts
                else "本周所有自习块与固定课程及记忆禁忌时段 0 冲突！"
            ),
        },
    }


@router.post("/sync")
async def sync_schedule(
    req: ScheduleSyncRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    if req.mode == "CAS" and not user.is_demo:
        try:
            session_id = portal_session_id(user.user_id, req.hzau_session_id)
            result = await asyncio.wait_for(
                fetch_portal_courses(session_id), timeout=settings.hzau_request_timeout,
            )
        except PortalSessionExpired as exc:
            raise HTTPException(status_code=401, detail=str(exc)) from exc
        except Exception as exc:
            raise HTTPException(status_code=502, detail="同步课表失败，请确认校园网络后重试。") from exc
    elif user.is_demo:
        result = {"courses": get_mock_courses(), "semester": req.semester}
    else:
        raise HTTPException(status_code=400, detail="校园账号请使用教务同步或导入 .ics 课表。")

    write_synced_courses(db, user.user_id, result)
    db.commit()
    return {
        "used_mode": "MOCK" if user.is_demo else "CAS",
        "fallback_triggered": user.is_demo and req.mode != "MOCK",
        "fallback_reason": "演示账号使用课表快照" if user.is_demo and req.mode != "MOCK" else "",
        "synced_count": len(result["courses"]),
        "courses": [c.model_dump() for c in result["courses"]],
    }


@router.get("/tasks")
def list_tasks(
    status: str = Query(default="ALL"),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    q = db.query(DDLTask).filter(DDLTask.user_id == user.user_id)
    if status.upper() != "ALL":
        q = q.filter(DDLTask.status == status.upper())
    tasks = q.order_by(DDLTask.deadline.asc()).all()
    return {
        "tasks": [
            {
                "task_id": t.task_id,
                "title": t.title,
                "course_name": t.course_name,
                "description": t.description,
                "deadline": t.deadline.isoformat(),
                "estimated_minutes": t.estimated_minutes,
                "priority": t.priority,
                "status": t.status,
                "source_type": t.source_type,
            }
            for t in tasks
        ]
    }


@router.post("/tasks")
def create_task(
    req: DDLTaskCreateRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    task = DDLTask(
        user_id=user.user_id,
        title=req.title,
        course_name=req.course_name,
        description=req.description,
        deadline=req.deadline,
        estimated_minutes=req.estimated_minutes,
        priority=req.priority,
        status="TODO",
        source_type="MANUAL",
    )
    db.add(task)
    db.commit()
    db.refresh(task)
    return {"task_id": task.task_id, "title": task.title, "status": task.status}


@router.post("/plan/preview")
def preview_plan(
    req: DDLTaskCreateRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    courses = db.query(Course).filter(Course.user_id == user.user_id).all()
    existing_blocks = db.query(StudyTimeBlock).filter(StudyTimeBlock.user_id == user.user_id).all()
    memories = active_memory_query(db, user.user_id).all()
    return generate_study_plan(
        title=req.title,
        deadline=req.deadline,
        estimated_minutes=req.estimated_minutes,
        courses=courses,
        existing_blocks=existing_blocks,
        memories=memories,
    )


@router.post("/plan/confirm")
def confirm_plan(
    req: PlanConfirmRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    if not req.blocks:
        raise HTTPException(status_code=400, detail="请选择至少一个学习时段。")
    task = None
    if req.task_id is not None:
        task = db.query(DDLTask).filter(DDLTask.task_id == req.task_id, DDLTask.user_id == user.user_id).first()
        if task is None:
            raise HTTPException(status_code=404, detail="待办任务不存在")
        if task.status in {"DONE", "SCHEDULED"}:
            raise HTTPException(status_code=409, detail="此待办已完成或已安排学习时段")
    now = campus_time()
    deadline = campus_time(task.deadline if task else req.task_data.deadline)
    windows = sorted((campus_time(block.start_time), campus_time(block.end_time)) for block in req.blocks)
    if any(start < now or end <= start or end > deadline for start, end in windows):
        raise HTTPException(status_code=400, detail="学习时段必须在当前时间与任务截止时间之间。")
    if any(first[1] > second[0] for first, second in zip(windows, windows[1:])):
        raise HTTPException(status_code=409, detail="所选学习时段互相重叠。")
    courses = db.query(Course).filter(Course.user_id == user.user_id).all()
    existing_blocks = db.query(StudyTimeBlock).filter(StudyTimeBlock.user_id == user.user_id).all()
    candidate_blocks = [
        {
            "sub_title": b.sub_title,
            "start_time": b.start_time,
            "end_time": b.end_time,
        }
        for b in req.blocks
    ]
    conflicts = check_block_conflicts(candidate_blocks, courses, existing_blocks)
    if conflicts:
        detail_msg = "；".join(f"{c['sub_title']} 与 {c['conflict_with']} 时间冲突 ({c['window']})" for c in conflicts[:3])
        raise HTTPException(status_code=409, detail=f"排程存在时间冲突，已拦截保存：{detail_msg}")

    if task is not None:
        task.status = "SCHEDULED"
    if task is None:
        task = DDLTask(
            user_id=user.user_id,
            title=req.task_data.title,
            course_name=req.task_data.course_name,
            description=req.task_data.description,
            deadline=req.task_data.deadline,
            estimated_minutes=req.task_data.estimated_minutes,
            priority=req.task_data.priority,
            status="SCHEDULED",
            source_type="CHAT_TEXT",
        )
        db.add(task)
        db.flush()

    created_blocks = []
    for b in req.blocks:
        blk = StudyTimeBlock(
            task_id=task.task_id,
            user_id=user.user_id,
            sub_title=b.sub_title,
            start_time=campus_time(b.start_time),
            end_time=campus_time(b.end_time),
            suggested_location=b.suggested_location,
            plan_reason=b.plan_reason,
            block_status="CONFIRMED",
        )
        db.add(blk)
        db.flush()
        created_blocks.append(blk.block_id)

    db.commit()
    return {
        "plan_id": req.plan_id,
        "task_id": task.task_id,
        "block_ids": created_blocks,
        "status": "CONFIRMED",
    }


@router.patch("/tasks/{task_id}/status")
def update_task_status(
    task_id: int,
    req: DDLTaskStatusPatch,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    task = db.query(DDLTask).filter(DDLTask.task_id == task_id, DDLTask.user_id == user.user_id).first()
    if not task:
        raise HTTPException(status_code=404, detail="待办任务不存在")
    task.status = req.status
    if req.status == "DONE":
        db.query(StudyTimeBlock).filter(StudyTimeBlock.task_id == task_id).update({"block_status": "COMPLETED"})
    db.commit()
    return {"task_id": task.task_id, "status": task.status}


@router.delete("/tasks/{task_id}")
def delete_task(
    task_id: int,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    task = db.query(DDLTask).filter(DDLTask.task_id == task_id, DDLTask.user_id == user.user_id).first()
    if not task:
        raise HTTPException(status_code=404, detail="待办任务不存在")
    db.delete(task)
    db.commit()
    return {"deleted": True, "task_id": task_id}


@router.patch("/blocks/{block_id}")
def patch_study_block(
    block_id: int,
    req: StudyBlockPatchRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    """供 Flutter 端「微调时段」按钮使用：校验与固定课及其他自习块 0 冲突后更新。"""
    block = (
        db.query(StudyTimeBlock)
        .filter(StudyTimeBlock.block_id == block_id, StudyTimeBlock.user_id == user.user_id)
        .first()
    )
    if not block:
        raise HTTPException(status_code=404, detail="自习时间块不存在")

    new_start = req.start_time or block.start_time
    new_end = req.end_time or block.end_time
    if new_end <= new_start:
        raise HTTPException(status_code=400, detail="结束时间必须晚于开始时间")

    courses = db.query(Course).filter(Course.user_id == user.user_id).all()
    other_blocks = (
        db.query(StudyTimeBlock)
        .filter(StudyTimeBlock.user_id == user.user_id, StudyTimeBlock.block_id != block_id)
        .all()
    )
    conflicts = check_block_conflicts(
        [{"sub_title": req.sub_title or block.sub_title, "start_time": new_start, "end_time": new_end}],
        courses,
        other_blocks,
    )
    if conflicts:
        detail_msg = "；".join(f"{c['sub_title']} 与 {c['conflict_with']} 冲突 ({c['window']})" for c in conflicts[:2])
        raise HTTPException(status_code=409, detail=f"微调后的时段存在冲突：{detail_msg}")

    if req.sub_title is not None:
        block.sub_title = req.sub_title
    block.start_time = new_start
    block.end_time = new_end
    if req.suggested_location is not None:
        block.suggested_location = req.suggested_location
    if req.block_status is not None:
        block.block_status = req.block_status

    db.commit()
    db.refresh(block)
    return {
        "block_id": block.block_id,
        "task_id": block.task_id,
        "sub_title": block.sub_title,
        "start_time": block.start_time.isoformat(),
        "end_time": block.end_time.isoformat(),
        "suggested_location": block.suggested_location,
        "block_status": block.block_status,
    }
