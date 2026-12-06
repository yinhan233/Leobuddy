from __future__ import annotations

import uuid
from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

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
    rows = q.order_by(Memory.updated_at.desc()).all()
    return [
        MemoryResponse(
            memory_id=r.memory_id,
            category=r.category,
            content=r.content,
            source_type=r.source_type,
            updated_at=r.updated_at,
        )
        for r in rows
    ]


@router.post("", response_model=MemoryResponse)
def create_memory(
    req: MemoryCreateRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> MemoryResponse:
    from app.agent.memory_worker import upsert_memory_with_dedup

    content = req.content.strip()
    if not content:
        raise HTTPException(status_code=400, detail="记忆内容不能为空")
    res = upsert_memory_with_dedup(
        db=db,
        user_id=user.user_id,
        category=req.category,
        content=content,
        source_type="MANUAL",
    )
    mem = db.query(Memory).filter(Memory.memory_id == res["memory_id"]).first()
    assert mem is not None
    return MemoryResponse(
        memory_id=mem.memory_id,
        category=mem.category,
        content=mem.content,
        source_type=mem.source_type,
        updated_at=mem.updated_at,
    )


@router.put("/{memory_id}", response_model=MemoryResponse)
def update_memory(
    memory_id: int,
    req: MemoryUpdateRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> MemoryResponse:
    mem = db.query(Memory).filter(Memory.memory_id == memory_id, Memory.user_id == user.user_id).first()
    if not mem:
        raise HTTPException(status_code=404, detail="记忆条目不存在")
    mem.category = req.category
    mem.content = req.content.strip()
    db.commit()
    db.refresh(mem)
    return MemoryResponse(
        memory_id=mem.memory_id,
        category=mem.category,
        content=mem.content,
        source_type=mem.source_type,
        updated_at=mem.updated_at,
    )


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
    mem = db.query(Memory).filter(Memory.memory_id == memory_id, Memory.user_id == user.user_id).first()
    if not mem:
        raise HTTPException(status_code=404, detail="记忆条目不存在")
    db.delete(mem)
    db.commit()
    return {"deleted_count": 1, "success": True}
