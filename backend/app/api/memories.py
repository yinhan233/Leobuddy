from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from app.agent.memory_worker import begin_memory_write, campus_time, memory_payload, upsert_memory_with_dedup, validate_expiry
from app.core.security import get_current_user
from app.db.database import get_db
from app.db.models import Memory, User
from app.schemas.dto import MemoryCreateRequest, MemoryResponse, MemoryUpdateRequest

router = APIRouter(prefix="/api/memories", tags=["Memories"])


@router.get("/stats")
def get_memory_stats(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, int]:
    """返回三维个人记忆实时分类计数，供 Flutter 记忆中心顶部筛选标签渲染。"""
    rows = db.query(Memory.category).filter(Memory.user_id == user.user_id).all()
    counts = {"ALL": len(rows), "PROFILE": 0, "HABIT": 0, "GOAL": 0}
    for (cat,) in rows:
        if cat in counts:
            counts[cat] += 1
    return counts


@router.get("", response_model=list[MemoryResponse])
def list_memories(
    category: str = Query(default="ALL"),
    keyword: str = Query(default=""),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[MemoryResponse]:
    q = db.query(Memory).filter(Memory.user_id == user.user_id)
    if category.upper() != "ALL":
        q = q.filter(Memory.category == category.upper())
    if keyword.strip():
        q = q.filter(Memory.content.contains(keyword.strip()))
    rows = q.order_by(Memory.updated_at.desc(), Memory.memory_id.desc()).all()
    now = campus_time()
    return [MemoryResponse(**memory_payload(row, now)) for row in rows]


@router.post("", response_model=MemoryResponse)
def create_memory(
    req: MemoryCreateRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> MemoryResponse:
    try:
        result = upsert_memory_with_dedup(
            db, user.user_id, req.category, req.content, "MANUAL", req.expires_at,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    return MemoryResponse(**result)


@router.put("/{memory_id}", response_model=MemoryResponse)
def update_memory(
    memory_id: int,
    req: MemoryUpdateRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> MemoryResponse:
    begin_memory_write(db)
    mem = db.query(Memory).filter(Memory.memory_id == memory_id, Memory.user_id == user.user_id).first()
    if not mem:
        raise HTTPException(status_code=404, detail="记忆条目不存在")
    content = req.content.strip()
    if not content:
        raise HTTPException(status_code=400, detail="记忆内容不能为空")
    if "expires_at" in req.model_fields_set:
        try:
            mem.expires_at = validate_expiry(req.expires_at)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail=str(exc)) from exc
    mem.category = req.category
    mem.content = content
    db.commit()
    db.refresh(mem)
    return MemoryResponse(**memory_payload(mem))


@router.delete("/clear-all")
def clear_all_memories(
    confirm: bool = Query(default=False),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    if not confirm:
        raise HTTPException(status_code=400, detail="请传入 confirm=true 二次确认清空全部个人记忆")
    deleted = db.query(Memory).filter(Memory.user_id == user.user_id).delete()
    db.commit()
    return {"deleted_count": deleted, "success": True}


@router.delete("/{memory_id}")
def delete_memory(
    memory_id: int,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    begin_memory_write(db)
    mem = db.query(Memory).filter(Memory.memory_id == memory_id, Memory.user_id == user.user_id).first()
    if not mem:
        raise HTTPException(status_code=404, detail="记忆条目不存在")
    db.delete(mem)
    db.commit()
    return {"deleted_count": 1, "success": True}
