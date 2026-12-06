from __future__ import annotations

import re
import uuid
from typing import Any

from sqlalchemy.orm import Session

from app.db.models import Memory

# 互斥主题规则：同分类下命中同一主题关键词时，执行原位覆盖更新，避免产生逻辑矛盾
_CONFLICT_TOPIC_GROUPS: list[tuple[str, tuple[str, ...]]] = [
    ("study_location", ("自习", "图书馆", "综合楼", "逸夫楼", "三综", "四综", "二综", "一综")),
    ("major_profile", ("学院", "专业", "级", "本科生", "研究生")),
    ("sleep_habit", ("早八", "熬夜", "早起", "午休")),
]


def _detect_topic(text: str) -> str | None:
    for topic, keywords in _CONFLICT_TOPIC_GROUPS:
        if any(k in text for k in keywords):
            return topic
    return None


def _char_bigrams(text: str) -> set[str]:
    cleaned = re.sub(r"\s+", "", text)
    if len(cleaned) < 2:
        return {cleaned} if cleaned else set()
    return {cleaned[i : i + 2] for i in range(len(cleaned) - 1)}


def _text_similarity(a: str, b: str) -> float:
    ba, bb = _char_bigrams(a), _char_bigrams(b)
    if not ba or not bb:
        return 0.0
    return len(ba & bb) / max(1, len(ba | bb))


def upsert_memory_with_dedup(
    db: Session,
    user_id: int,
    category: str,
    content: str,
    source_type: str = "EXPLICIT",
) -> dict[str, Any]:
    """写入个人记忆前执行去重与互斥主题冲突消解（对应 MemoryDeduplicator）。"""
    cat = category.upper().strip()
    clean_content = content.strip()[:200]
    if not clean_content:
        raise ValueError("记忆内容不能为空")

    existing_rows = (
        db.query(Memory)
        .filter(Memory.user_id == user_id, Memory.category == cat)
        .order_by(Memory.updated_at.desc())
        .all()
    )

    new_topic = _detect_topic(clean_content)
    matched_rows = [
        row
        for row in existing_rows
        if row.content == clean_content
        or _text_similarity(row.content, clean_content) >= 0.72
        or bool(new_topic and _detect_topic(row.content) == new_topic)
    ]
    if matched_rows:
        primary = matched_rows[0]
        primary.content = clean_content
        primary.source_type = source_type.upper()
        for dup in matched_rows[1:]:
            db.delete(dup)
        db.commit()
        db.refresh(primary)
        return {"action": "MERGED", "memory_id": primary.memory_id, "category": primary.category, "content": primary.content}

    mem = Memory(
        user_id=user_id,
        category=cat,
        content=clean_content,
        source_type=source_type.upper(),
        vector_id=f"vec-{uuid.uuid4().hex}",
    )
    db.add(mem)
    db.commit()
    db.refresh(mem)
    return {"action": "INSERTED", "memory_id": mem.memory_id, "category": mem.category, "content": mem.content}


def extract_implicit_memories_from_text(user_text: str) -> list[tuple[str, str]]:
    """
    从普通用户对话中轻量抽取隐式长期记忆（无需阻塞主回复流）：
    - PROFILE：学院/年级/专业身份
    - HABIT：自习地点/作息偏好
    - GOAL：竞赛/考研/保研/六级等近期目标
    """
    text = (user_text or "").strip()
    if not text or text.startswith("记住") or "帮我记住" in text:
        return []

    extracted: list[tuple[str, str]] = []

    # 1. 身份画像（如：我是植科院2025级农学专业的 / 我是信科院大三学生）
    m_profile = re.search(
        r"我是([^，。！？?!\n]{2,28}?(?:学院|院|专业|学生|本科生|研究生|大一|大二|大三|大四|级[^，。！？?!\n]{0,12}))",
        text,
    )
    if m_profile:
        extracted.append(("PROFILE", m_profile.group(1).strip("的 ")))

    # 2. 学习与作息习惯
    m_habit = re.search(
        r"(?:我平时|我习惯|我喜欢|我不喜欢)([^，。！？?!\n]{3,36})",
        text,
    )
    if m_habit:
        extracted.append(("HABIT", m_habit.group(0).strip()))

    # 3. 近期目标
    m_goal = re.search(
        r"(?:最近在准备|正在准备|准备参加|打算考|目标是)([^，。！？?!\n]{3,36})",
        text,
    )
    if m_goal:
        extracted.append(("GOAL", m_goal.group(0).strip()))

    return extracted


def run_implicit_memory_extraction(db: Session, user_id: int, user_text: str) -> list[dict[str, Any]]:
    """执行隐式记忆抽取并去重落库，返回本轮更新的记忆列表。"""
    candidates = extract_implicit_memories_from_text(user_text)
    updated: list[dict[str, Any]] = []
    for cat, fact in candidates:
        res = upsert_memory_with_dedup(db, user_id=user_id, category=cat, content=fact, source_type="IMPLICIT")
        updated.append(res)
    return updated
