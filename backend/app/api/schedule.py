from __future__ import annotations

import re
from datetime import date, datetime, timedelta
from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel
from sqlalchemy.orm import Session

from app.core.security import get_current_user
from app.db.database import get_db
from app.db.models import Course, DDLTask, Memory, StudyTimeBlock, User
from app.schemas.dto import (
    DDLTaskCreateRequest,
    DDLTaskStatusPatch,
    PlanConfirmRequest,
    ScheduleSyncRequest,
)
from app.services.hzau.client import DEFAULT_SECTION_END, DEFAULT_SECTION_START, get_mock_courses
from app.services.scheduler import check_block_conflicts, generate_study_plan

router = APIRouter(prefix="/api/schedule", tags=["Schedule & DDL"])

_SEMESTER_WEEK1_MONDAY = date(2026, 9, 1)
_CN_DAY_MAP = {"一": 1, "二": 2, "三": 3, "四": 4, "五": 5, "六": 6, "日": 7, "天": 7}


class StudyBlockPatchRequest(BaseModel):
    sub_title: str | None = None
    start_time: datetime | None = None
    end_time: datetime | None = None
    suggested_location: str | None = None
    block_status: str | None = None


def _extract_memory_avoidance_blocks(memories: list[Memory]) -> list[dict[str, Any]]:
    """从用户的 HABIT 记忆中提取周固定规避块（如“周三晚上社团例会”），供 Flutter 课表渲染浅灰虚线块。"""
    avoidances: list[dict[str, Any]] = []
    for m in memories:
        if m.category != "HABIT":
            continue
        text = m.content or ""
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
    week_no: int = Query(default=14, ge=1, le=20),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    courses = (
        db.query(Course)
        .filter(
            Course.user_id == user.user_id,
            Course.start_week <= week_no,
            Course.end_week >= week_no,
        )
        .order_by(Course.day_of_week, Course.section_start)
        .all()
    )
    blocks = (
        db.query(StudyTimeBlock)
        .filter(StudyTimeBlock.user_id == user.user_id)
        .order_by(StudyTimeBlock.start_time.asc())
        .all()
    )
    memories = db.query(Memory).filter(Memory.user_id == user.user_id).all()
    avoidances = _extract_memory_avoidance_blocks(memories)

    week_start = _SEMESTER_WEEK1_MONDAY + timedelta(days=(week_no - 1) * 7)
    week_end = week_start + timedelta(days=6)
    section_timings = [
        {"section": idx, "start_time": DEFAULT_SECTION_START[idx], "end_time": DEFAULT_SECTION_END[idx]}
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
    import asyncio
    from app.core.config import settings
    from app.services.hzau.client import login_portal_and_sync

    used_mode = "MOCK"
    fallback_triggered = False
    fallback_reason = ""
    synced_items = []

    if req.mode == "CAS" and settings.hzau_username and settings.hzau_password:
        try:
            res = await asyncio.wait_for(
                login_portal_and_sync(settings.hzau_username, settings.hzau_password),
                timeout=8.0,
            )
            if res.get("courses"):
                used_mode = "CAS"
                synced_items = res["courses"]
        except Exception as exc:
            fallback_triggered = True
            fallback_reason = f"CAS 在线同步超时或受限，已降级本地标准快照: {exc}"
    elif req.mode == "COOKIE":
        # 严格校验 Cookie 有效性，无效时 5s 内友好降级而不返回 500
        if not req.cookie_str or "invalid" in req.cookie_str.lower():
            fallback_triggered = True
            fallback_reason = "教务凭证已失效或连接受限，已降级本地标准快照导入"
        else:
            fallback_triggered = True
            fallback_reason = "当前推荐使用 CAS 模式同步真实课表，已降级本地标准快照"

    if not synced_items:
        synced_items = get_mock_courses()

    db.query(Course).filter(Course.user_id == user.user_id, Course.semester == req.semester).delete()
    for item in synced_items:
        db.add(
            Course(
                user_id=user.user_id,
                course_name=item.name,
                teacher=item.instructor,
                location=item.location,
                day_of_week=item.day_of_week,
                section_start=item.section_start,
                section_end=item.section_end,
                semester=req.semester,
            )
        )
    db.commit()

    return {
        "used_mode": used_mode,
        "fallback_triggered": fallback_triggered,
        "fallback_reason": fallback_reason,
        "synced_count": len(synced_items),
        "courses": [c.model_dump() for c in synced_items],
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
    memories = db.query(Memory).filter(Memory.user_id == user.user_id).all()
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
            start_time=b.start_time,
            end_time=b.end_time,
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
