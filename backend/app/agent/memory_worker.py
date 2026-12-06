from __future__ import annotations

import re
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any

from sqlalchemy import or_
from sqlalchemy.orm import Query, Session

from app.db.models import Memory

CAMPUS_TZ = timezone(timedelta(hours=8))
_LOCATIONS = {
    "第三综合楼": "第三综合楼", "三综": "第三综合楼",
    "第四综合楼": "第四综合楼", "四综": "第四综合楼",
    "第二综合楼": "第二综合楼", "二综": "第二综合楼",
    "第一综合楼": "第一综合楼", "一综": "第一综合楼",
    "逸夫楼": "逸夫楼", "图书馆": "图书馆",
}
_LOCATION_PATTERN = re.compile("|".join(_LOCATIONS))
_WEEKDAY = re.compile(r"(?:周|星期|礼拜)([一二三四五六日天1-7])")
_WEEKDAY_INDEX = dict(zip("一二三四五六日天1234567", (0, 1, 2, 3, 4, 5, 6, 6, 0, 1, 2, 3, 4, 5, 6)))
_AVOIDANCE = re.compile(r"别排|别安排|不排|不安排|不要|不可|不能|避开|避免|例会|组会|开会|会议|值班|兼职|有事|禁止")
_PERIOD_PATTERNS = (
    ("evening", re.compile(r"晚[上间]|夜间|(?<=[一二三四五六日天1-7])晚|19[:：]00|20[:：]00|21[:：]00|19点")),
    ("afternoon", re.compile(r"下午|14[:：]00|15[:：]00|16[:：]10|17[:：]00")),
    ("morning", re.compile(r"上午|早上|10[:：]10|11[:：]00")),
)
_REMEMBER = re.compile(r"^(?:你好[，, ]*)?(?:请\s*)?(?:帮我\s*)?(?:记住|记下|记录一下)[\s，,：:]*")
_FORGET = re.compile(r"^(?:请\s*)?(?:帮我\s*)?(?:忘掉|忘记|遗忘|删除记忆)[\s，,：:]*")
_CHANGE = re.compile(
    r"^(?:我)?(?:现在|以后|最近|这周|本周|从现在起|从今以后)?(?:都|先|想|要)?(?:改[去成到为]|换[去成到为])"
    r"|^(?:我)?(?:以后|从今以后|从现在起)(?:都|会)?(?:在|去).{1,12}自习"
    r"|^(?:请)?(?:帮我)?把.{1,25}(?:改成|改为|更新为|换成)"
)
_TIME_SUFFIX = r"(?:\s*(?P<period>晚上|下午|上午|晚)?\s*(?P<hour>\d{1,2})[:：](?P<minute>\d{2}))?\s*(?P<before>以前|之前|前)?"
_DATE = re.compile(
    r"(?P<lead>截止(?:到)?|截至|直到|到|有效至)?\s*(?:(\d{4})\s*[年/-]\s*)?"
    r"(\d{1,2})\s*[月/-]\s*(\d{1,2})(?!\d)\s*[日号]?"
    + _TIME_SUFFIX
)
_WEEK_CUTOFF = re.compile(
    r"(?:截止(?:到)?|截至|直到|到|有效至)\s*(?P<week>本|这|下)?(?:周|星期)(?P<day>[一二三四五六日天1-7])"
    + _TIME_SUFFIX
)


def campus_time(value: datetime | None = None) -> datetime:
    """The database and planner store naive Beijing wall time for deadlines."""
    dt = value if value is not None else datetime.now(CAMPUS_TZ)
    return dt.astimezone(CAMPUS_TZ).replace(tzinfo=None) if dt.tzinfo else dt


def active_memory_query(db: Session, user_id: int, at: datetime | None = None) -> Query:
    return db.query(Memory).filter(
        Memory.user_id == user_id,
        or_(Memory.expires_at.is_(None), Memory.expires_at > campus_time(at)),
    )


def begin_memory_write(db: Session) -> None:
    """Serialize SQLite read-modify-write operations on memory rows."""
    connection = db.connection()
    if connection.dialect.name == "sqlite" and not connection.connection.driver_connection.in_transaction:
        connection.exec_driver_sql("BEGIN IMMEDIATE")


def study_location(text: str) -> str | None:
    for match in reversed(list(_LOCATION_PATTERN.finditer(text))):
        if not re.search(r"(?:不去|不再去|不想去|不要去|不在)\s*$", text[:match.start()]):
            return _LOCATIONS[match.group()]
    return None


def mentioned_periods(text: str) -> tuple[str, ...]:
    return tuple(period for period, pattern in _PERIOD_PATTERNS if pattern.search(text))


def habit_key(text: str) -> str | None:
    day = _WEEKDAY.search(text)
    periods = mentioned_periods(text)
    if day and _AVOIDANCE.search(text):
        weekday = _WEEKDAY_INDEX[day[1]] + 1
        return f"avoid:{weekday}:{','.join(periods) or 'all'}"
    if study_location(text) and re.search(r"自习|习惯|偏好|常去|平时|通常|改去|换去|先去", text):
        return "study_location"
    if "早八" in text:
        return "after_early8"
    if periods and re.search(r"学习|自习|偏好|习惯", text):
        return "study_time"
    return None


def _key(category: str, content: str) -> str | None:
    return habit_key(content) if category == "HABIT" else None


def ordered_active_memories(rows: list[Memory], at: datetime | None = None) -> list[Memory]:
    moment = campus_time(at)
    active = (row for row in rows if row.expires_at is None or moment < row.expires_at)
    return sorted(
        active,
        key=lambda row: (row.expires_at is not None, row.updated_at or datetime.min, row.memory_id or 0),
        reverse=True,
    )


def effective_memories(rows: list[Memory], at: datetime | None = None) -> list[Memory]:
    seen: set[str] = set()
    result: list[Memory] = []
    for row in ordered_active_memories(rows, at):
        key = _key(row.category, row.content)
        if key and key in seen:
            continue
        if key:
            seen.add(key)
        result.append(row)
    return result


def recall_memories(db: Session, user_id: int, prompt: str, limit: int = 6) -> list[Memory]:
    rows = effective_memories(active_memory_query(db, user_id).all())
    relevant = set()
    if re.search(r"自习|安排|排程|作息|习惯|偏好|地点|时段|课表|睡", prompt):
        relevant.add("HABIT")
    if re.search(r"专业|学院|年级|培养方案|保研|转专业|画像", prompt):
        relevant.add("PROFILE")
    if re.search(r"目标|备考|准备|考试|六级|竞赛", prompt):
        relevant.add("GOAL")
    if re.search(r"记得|记忆|了解我", prompt) and not relevant:
        relevant.update(("PROFILE", "HABIT", "GOAL"))
    return [row for row in rows if row.category in relevant][:limit]


def describe_memories(db: Session, user_id: int, prompt: str) -> str:
    rows = recall_memories(db, user_id, prompt)
    return "\n".join(f"- {row.content}" for row in rows) if rows else "目前没有相关的有效记忆。"


def memory_payload(row: Memory, at: datetime | None = None) -> dict[str, Any]:
    expiry = row.expires_at
    return {
        "memory_id": row.memory_id,
        "category": row.category,
        "content": row.content,
        "source_type": row.source_type,
        "updated_at": row.updated_at.isoformat(),
        "expires_at": expiry.replace(tzinfo=CAMPUS_TZ).isoformat() if expiry else None,
        "is_expired": expiry is not None and expiry <= campus_time(at),
    }


def _date_cutoff(day: datetime, match: re.Match) -> datetime:
    hour = match["hour"]
    if hour is None:
        return day if match["before"] else day + timedelta(days=1)
    clock_hour = int(hour)
    if match["period"] in {"晚上", "下午", "晚"} and 1 <= clock_hour < 12:
        clock_hour += 12
    return day.replace(hour=clock_hour, minute=int(match["minute"]))


def parse_expiry(text: str, now: datetime) -> datetime | None:
    for match in _DATE.finditer(text):
        if match["lead"] or match["before"]:
            _, year, month, day, *_ = match.groups()
            return _date_cutoff(datetime(int(year or now.year), int(month), int(day)), match)
    midnight = now.replace(hour=0, minute=0, second=0, microsecond=0)
    week = _WEEK_CUTOFF.search(text)
    if week:
        days = _WEEKDAY_INDEX[week["day"]] - now.weekday()
        if week["week"] == "下":
            days += 7
        elif week["week"] is None:
            days %= 7
        return _date_cutoff(midnight + timedelta(days=days), week)
    if re.search(r"本周|这周|本星期|这个星期", text):
        return midnight + timedelta(days=7 - now.weekday())
    if re.search(r"明天|明晚", text):
        return midnight + timedelta(days=2)
    if re.search(r"今天|今晚", text):
        return midnight + timedelta(days=1)
    return None


def validate_expiry(expires_at: datetime | None, now: datetime | None = None) -> datetime | None:
    if expires_at is None:
        return None
    expiry = campus_time(expires_at)
    if expiry <= campus_time(now):
        raise ValueError("有效期须晚于当前时间")
    return expiry


def upsert_memory_with_dedup(
    db: Session,
    user_id: int,
    category: str,
    content: str,
    source_type: str = "EXPLICIT",
    expires_at: datetime | None = None,
    *,
    end_temporary: bool = False,
) -> dict[str, Any]:
    cat = category.upper().strip()
    source = source_type.upper().strip()
    if cat not in {"PROFILE", "HABIT", "GOAL"} or source not in {"MANUAL", "IMPLICIT", "EXPLICIT"}:
        raise ValueError("记忆分类或来源无效")
    clean_content = content.strip()
    if not 1 <= len(clean_content) <= 200:
        raise ValueError("记忆内容须在 1～200 字之间")

    now = campus_time()
    expiry = validate_expiry(expires_at, now)
    begin_memory_write(db)
    rows = (
        active_memory_query(db, user_id, now)
        .filter(Memory.category == cat)
        .order_by(Memory.updated_at.desc(), Memory.memory_id.desc())
        .all()
    )
    key = _key(cat, clean_content)
    matching = [
        row for row in rows if (row.expires_at is None) == (expiry is None)
        and (row.content.rstrip("。！!? ") == clean_content.rstrip("。！!? ") or (key and _key(cat, row.content) == key))
    ]
    mem = matching[0] if matching else None
    retired = []
    if end_temporary and expiry is None and key:
        retired = [row for row in rows if row.expires_at is not None and _key(cat, row.content) == key]
        for row in retired:
            row.expires_at = now
    if mem and not retired and (source == "IMPLICIT" or (
        mem.content.rstrip("。！!? ") == clean_content.rstrip("。！!? ") and mem.expires_at == expiry
    )):
        result = {"action": "UNCHANGED", **memory_payload(mem, now)}
        db.commit()
        return result

    if mem:
        unrelated = [
            part.strip() for part in re.split(r"[，,。；;]", mem.content)
            if key and _key(cat, part) not in (None, key)
        ]
        mem.content = "，".join([clean_content, *unrelated])[:200] if unrelated else clean_content
        mem.source_type = source
        mem.expires_at = expiry
        action = "MERGED"
    else:
        mem = Memory(
            user_id=user_id, category=cat, content=clean_content, source_type=source,
            expires_at=expiry, vector_id=f"vec-{uuid.uuid4().hex}",
        )
        db.add(mem)
        action = "INSERTED"
    db.commit()
    db.refresh(mem)
    return {"action": action, **memory_payload(mem, now)}


def extract_implicit_memories_from_text(user_text: str) -> list[tuple[str, str]]:
    text = user_text.strip()
    if _REMEMBER.match(text) or _FORGET.match(text) or text.startswith(("如果", "假如", "假设", "比如")):
        return []

    extracted = []
    for clause in re.split(r"[，,。！？?!\n]", text):
        clause = clause.strip()
        if re.match(r"我是.{1,32}(?:学院|专业|本科生|研究生|大[一二三四]|\d{2,4}级)", clause):
            extracted.append(("PROFILE", clause.removeprefix("我是").rstrip("的 ")))
        elif re.match(r"(?:我平时|我习惯|我喜欢|我不喜欢|我通常).{3,64}$", clause):
            if not re.search(r"今天|今晚|明天|明晚|这一次|这次|下周", clause):
                extracted.append(("HABIT", clause))
        elif re.match(r"(?:我)?(?:最近在准备|正在准备|打算考|目标是|准备参加|正在备考).{2,64}$", clause):
            extracted.append(("GOAL", clause))
        elif re.match(r"(?:我)?(?:这周|本周|到\s*(?:\d|[本这下]?周)|截至)", clause) and habit_key(clause):
            extracted.append(("HABIT", clause))
    return extracted


def run_implicit_memory_extraction(db: Session, user_id: int, user_text: str) -> list[dict[str, Any]]:
    now = campus_time()
    updated = []
    for category, fact in extract_implicit_memories_from_text(user_text):
        try:
            result = upsert_memory_with_dedup(
                db, user_id, category, fact, "IMPLICIT", parse_expiry(fact, now),
            )
        except ValueError:
            continue
        if result["action"] != "UNCHANGED":
            updated.append(result)
    return updated


def handle_memory_command(db: Session, user_id: int, prompt: str) -> tuple[str, list[dict[str, Any]]] | None:
    text = prompt.strip().rstrip("。！! ")
    if re.match(r"^(?:请问[，, ]*)?(?:你(?:还)?记得|你记住了什么|记忆里)", text):
        return (describe_memories(db, user_id, text), [])
    forget = _FORGET.match(text)
    if forget:
        target = re.sub(r"^(?:(?:我)?之前的|我以前的|我的|这条)", "", text[forget.end():]).strip()
        begin_memory_write(db)
        rows = db.query(Memory).filter(Memory.user_id == user_id).all()
        if "临时" in target:
            rows = [row for row in rows if row.expires_at and row.expires_at > campus_time()]
        elif "长期" in target:
            rows = [row for row in rows if row.expires_at is None]
        if re.search(r"(?:常去|常用|自习|学习)地点", target):
            rows = [row for row in rows if _key(row.category, row.content) == "study_location"]
        elif target not in {"临时偏好", "临时记忆"}:
            rows = [row for row in rows if target and target in row.content]
        if len(rows) != 1:
            db.rollback()
            return ("请指出要遗忘的具体记忆，或在记忆中心选择对应条目。", [])
        row = rows[0]
        result = {"action": "DELETED", **memory_payload(row)}
        db.delete(row)
        db.commit()
        return (f"已遗忘「{result['content']}」。", [result])

    remember = _REMEMBER.match(text)
    content = text[remember.end():] if remember else text
    key = habit_key(content)
    changed = bool(key and _CHANGE.search(content) and not re.search(r"[？?]|^(?:如果|假如)", content))
    if not remember and not changed:
        return None
    if not content:
        return ("请告诉我具体想记住什么。", [])
    category = "HABIT"
    if re.match(r"我是|我的(?:学院|专业|年级)", content) and not key:
        category = "PROFILE"
    elif re.search(r"目标是|备考|正在准备|打算考|计划参加", content) and not key:
        category = "GOAL"
    try:
        expiry = parse_expiry(content, campus_time())
        if expiry is None and re.search(r"临时|有效期|截止|直到|下周", content):
            return ("这条记忆要用到什么时候？可以给我一个日期。", [])
        result = upsert_memory_with_dedup(
            db, user_id, category, content, "EXPLICIT", expiry, end_temporary=changed,
        )
    except ValueError as exc:
        message = str(exc) if re.search(r"有效期|记忆", str(exc)) else "请核对记忆的到期日期。"
        return (message, [])
    prefix = {"MERGED": "已更新", "INSERTED": "已记住", "UNCHANGED": "已记过"}[result["action"]]
    expiry_note = f"（到 {expiry:%m月%d日 %H:%M} 失效）" if expiry else ""
    return (f"{prefix}「{content}」{expiry_note}。", [result] if result["action"] != "UNCHANGED" else [])
