from __future__ import annotations

import re
import uuid
from datetime import date, datetime, time, timedelta
from typing import Any

from app.agent.memory_worker import campus_time, habit_key, mentioned_periods, ordered_active_memories, study_location
from app.db.models import Course, Memory, StudyTimeBlock

# HZAU standard class timetable (sections 1..12), aligned with
# app.services.hzau.client.DEFAULT_SECTION_START / DEFAULT_SECTION_END.
SECTION_START: dict[int, str] = {
    1: "08:00",
    2: "09:00",
    3: "10:10",
    4: "11:10",
    5: "14:00",
    6: "15:00",
    7: "16:10",
    8: "17:10",
    9: "19:00",
    10: "20:00",
    11: "21:00",
    12: "21:55",
}

SECTION_END: dict[int, str] = {
    1: "08:50",
    2: "09:50",
    3: "11:00",
    4: "12:00",
    5: "14:50",
    6: "15:50",
    7: "17:00",
    8: "18:00",
    9: "19:50",
    10: "20:50",
    11: "21:50",
    12: "22:45",
}

_CANDIDATE_WINDOWS: tuple[tuple[str, str, str, str], ...] = (
    ("10:10", "12:00", "morning", "上午 10:10-12:00"),
    ("14:00", "16:00", "afternoon", "下午 14:00-16:00"),
    ("16:10", "18:00", "afternoon", "下午 16:10-18:00"),
    ("19:00", "21:00", "evening", "晚上 19:00-21:00"),
)

_WEEKDAY_CHAR_MAP: dict[str, int] = {
    "一": 1,
    "二": 2,
    "三": 3,
    "四": 4,
    "五": 5,
    "六": 6,
    "日": 7,
    "天": 7,
    "1": 1,
    "2": 2,
    "3": 3,
    "4": 4,
    "5": 5,
    "6": 6,
    "7": 7,
}

_PERIOD_LABELS = {"morning": "上午", "afternoon": "下午", "evening": "晚上"}

_NEGATIVE_MARKERS: tuple[str, ...] = (
    "不可",
    "不能",
    "不要",
    "别排",
    "别安排",
    "不喜欢",
    "不排",
    "不安排",
    "避开",
    "避免",
    "固定",
    "例会",
    "社团",
    "开会",
    "会议",
    "值班",
    "兼职",
    "有事",
    "禁止",
)


def _to_naive_dt(value: datetime | str) -> datetime:
    dt = datetime.fromisoformat(value) if isinstance(value, str) else value
    return campus_time(dt)


def _parse_hhmm(hhmm: str) -> time:
    hour_str, minute_str = hhmm.split(":", 1)
    return time(int(hour_str), int(minute_str))


def _intervals_overlap(
    a_start: datetime,
    a_end: datetime,
    b_start: datetime,
    b_end: datetime,
) -> bool:
    """Strict half-open interval [start_time, end_time) overlap check."""
    return a_start < b_end and b_start < a_end


def _course_window_on_date(course: Course, target_date: date) -> tuple[datetime, datetime]:
    start_str = SECTION_START.get(course.section_start, "08:00")
    end_str = SECTION_END.get(course.section_end, "22:45")
    c_start = datetime.combine(target_date, _parse_hhmm(start_str))
    c_end = datetime.combine(target_date, _parse_hhmm(end_str))
    if c_end <= c_start:
        c_end = c_start + timedelta(minutes=50)
    return c_start, c_end


def _format_window(start_dt: datetime, end_dt: datetime) -> str:
    return f"{start_dt.strftime('%Y-%m-%d %H:%M')}-{end_dt.strftime('%H:%M')}"


def check_block_conflicts(
    blocks: list[dict[str, Any]],
    courses: list[Course],
    existing_blocks: list[StudyTimeBlock],
) -> list[dict[str, Any]]:
    """Check candidate study blocks against courses and non-skipped existing blocks."""
    conflicts: list[dict[str, Any]] = []

    for block in blocks:
        b_start = _to_naive_dt(block["start_time"])
        b_end = _to_naive_dt(block["end_time"])
        sub_title = str(block.get("sub_title", ""))
        b_date = b_start.date()
        b_weekday = b_start.isoweekday()

        for course in courses:
            if course.day_of_week != b_weekday:
                continue
            c_start, c_end = _course_window_on_date(course, b_date)
            if _intervals_overlap(b_start, b_end, c_start, c_end):
                conflicts.append(
                    {
                        "sub_title": sub_title,
                        "conflict_with": course.course_name,
                        "conflict_type": "COURSE",
                        "window": _format_window(c_start, c_end),
                    }
                )

        for existing in existing_blocks:
            status = str(getattr(existing, "block_status", "CONFIRMED")).upper()
            if status == "SKIPPED":
                continue
            e_start = _to_naive_dt(existing.start_time)
            e_end = _to_naive_dt(existing.end_time)
            if _intervals_overlap(b_start, b_end, e_start, e_end):
                conflicts.append(
                    {
                        "sub_title": sub_title,
                        "conflict_with": existing.sub_title,
                        "conflict_type": "STUDY_BLOCK",
                        "window": _format_window(e_start, e_end),
                    }
                )

    return conflicts


def _parse_memories(memories: list[Memory]) -> dict[str, Any]:
    preferred_location = "图书馆/综合楼"
    avoid_after_early8 = False
    preferred_period = None
    skip_weekday_periods: set[tuple[int, str]] = set()

    location_found = False
    for mem in memories:
        text = mem.content.strip()
        if not text:
            continue

        if not location_found and habit_key(text) == "study_location":
            location = study_location(text)
            if location:
                preferred_location = location
                location_found = True

        if "早八" in text:
            avoid_after_early8 = True

        # Inspect clauses separately so a weekly-avoidance clause like
        # "周三晚上19:00-21:00固定有社团例会，不可安排..." does not trigger evening preference.
        clauses = [c.strip() for c in re.split(r"[，,。；;\n]+", text) if c.strip()]
        text_has_negative = any(neg in text for neg in _NEGATIVE_MARKERS)

        for clause in clauses:
            clause_has_negative = any(neg in clause for neg in _NEGATIVE_MARKERS)

            weekday_matches = re.findall(r"(?:周|星期|礼拜)([一二三四五六日天1-7])", clause)
            periods = mentioned_periods(clause)
            if weekday_matches and (clause_has_negative or text_has_negative):
                for wd_char in weekday_matches:
                    wd = _WEEKDAY_CHAR_MAP.get(wd_char)
                    if wd is not None:
                        for period in periods or _PERIOD_LABELS:
                            skip_weekday_periods.add((wd, period))
                continue

            if preferred_period is None and periods and not clause_has_negative:
                preferred_period = periods[0]

    return {
        "preferred_location": preferred_location,
        "avoid_after_early8": avoid_after_early8,
        "preferred_period": preferred_period,
        "skip_weekday_periods": skip_weekday_periods,
    }


def _has_early8_course(courses: list[Course], weekday: int) -> bool:
    return any(c.day_of_week == weekday and c.section_start <= 2 for c in courses)


def generate_study_plan(
    title: str,
    deadline: datetime,
    estimated_minutes: int,
    courses: list[Course],
    existing_blocks: list[StudyTimeBlock],
    memories: list[Memory],
    now: datetime | None = None,
) -> dict[str, Any]:
    """Generate a conflict-free personalized study plan before deadline."""
    ref_now = campus_time(now)
    dl = _to_naive_dt(deadline)
    earliest = ref_now + timedelta(minutes=15)

    habits = [mem for mem in memories if mem.category == "HABIT"]

    def has_conflict(start: datetime, end: datetime) -> bool:
        block = {"sub_title": title, "start_time": start, "end_time": end}
        return bool(check_block_conflicts([block], courses, existing_blocks))

    candidates: list[dict[str, Any]] = []
    if earliest < dl:
        total_days = (dl.date() - earliest.date()).days
        for offset in range(total_days + 1):
            cur_date = earliest.date() + timedelta(days=offset)
            weekday = cur_date.isoweekday()
            has_early8 = _has_early8_course(courses, weekday)

            for start_str, end_str, period, _label in _CANDIDATE_WINDOWS:
                raw_start = datetime.combine(cur_date, _parse_hhmm(start_str))
                raw_end = datetime.combine(cur_date, _parse_hhmm(end_str))
                slot_start = max(raw_start, earliest)
                slot_end = min(raw_end, dl)

                avail_minutes = int((slot_end - slot_start).total_seconds() // 60)
                if avail_minutes < 60:
                    continue

                windows = [(slot_start, slot_end)]
                if has_conflict(slot_start, slot_end):
                    if avail_minutes < 120:
                        continue
                    # Try splitting into 1-hour sub-windows if only part of the 2-hour window is busy.
                    sub_windows = [
                        (slot_start, slot_start + timedelta(minutes=60)),
                        (slot_end - timedelta(minutes=60), slot_end),
                    ]
                    windows = [(start, end) for start, end in sub_windows if not has_conflict(start, end)]

                for start, end in windows:
                    prefs = _parse_memories(ordered_active_memories(habits, start))
                    if (weekday, period) in prefs["skip_weekday_periods"]:
                        continue
                    location = prefs["preferred_location"]
                    score = 10
                    reasons = ["无课程冲突"]
                    if period == prefs["preferred_period"]:
                        score += 30
                        reasons.append(f"匹配{_PERIOD_LABELS[period]}学习偏好")
                    if period == "morning" and prefs["avoid_after_early8"] and has_early8:
                        score -= 50
                        reasons.append("早八课后兜底时段")
                    location_reason = "推荐地点" if location == "图书馆/综合楼" else "按记忆推荐"
                    reasons.append(f"{location_reason} {location}")
                    candidates.append({
                        "start_time": start,
                        "end_time": end,
                        "minutes": int((end - start).total_seconds() // 60),
                        "score": score,
                        "location": location,
                        "reason": "，".join(reasons),
                    })

    candidates.sort(key=lambda item: (-item["score"], item["start_time"]))

    selected: list[dict[str, Any]] = []
    allocated_minutes = 0
    target_minutes = max(0, int(estimated_minutes))

    for cand in candidates:
        if allocated_minutes >= target_minutes:
            break

        c_start: datetime = cand["start_time"]
        c_end: datetime = cand["end_time"]
        if any(_intervals_overlap(c_start, c_end, s["start_time"], s["end_time"]) for s in selected):
            continue

        remaining = target_minutes - allocated_minutes
        chunk_minutes = cand["minutes"]
        if remaining <= 60 and chunk_minutes > 60:
            c_end = c_start + timedelta(minutes=60)
            chunk_minutes = 60

        selected.append(
            {
                "start_time": c_start,
                "end_time": c_end,
                "minutes": chunk_minutes,
                "location": cand["location"],
                "reason": cand["reason"],
            }
        )
        allocated_minutes += chunk_minutes

    selected.sort(key=lambda item: item["start_time"])

    blocks_out: list[dict[str, Any]] = []
    total_blocks = len(selected)
    for idx, item in enumerate(selected, start=1):
        sub_title = f"{title}（阶段 {idx}）" if total_blocks > 1 else title
        blocks_out.append(
            {
                "sub_title": sub_title,
                "start_time": item["start_time"].isoformat(),
                "end_time": item["end_time"].isoformat(),
                "suggested_location": item["location"],
                "plan_reason": item["reason"],
            }
        )

    shortfall_minutes = max(0, target_minutes - allocated_minutes)
    return {
        "plan_id": f"plan-{uuid.uuid4().hex[:8]}",
        "conflict_warning": shortfall_minutes > 0,
        "shortfall_minutes": shortfall_minutes,
        "allocated_minutes": allocated_minutes,
        "blocks": blocks_out,
    }


def _extract_time_of_day(text: str) -> tuple[int, int] | None:
    m_colon = re.search(r"(\d{1,2})\s*[:：]\s*(\d{2})", text)
    if m_colon:
        hour = int(m_colon.group(1))
        minute = int(m_colon.group(2))
        if 0 <= hour <= 23 and 0 <= minute <= 59:
            return hour, minute

    m_cn = re.search(r"(上午|早上|中午|下午|晚上|今晚)?\s*(\d{1,2})\s*[点时](?:\s*(\d{1,2})\s*分?)?", text)
    if m_cn:
        period = m_cn.group(1) or ""
        hour = int(m_cn.group(2))
        minute = int(m_cn.group(3)) if m_cn.group(3) else 0
        if period in ("下午", "晚上", "今晚") and hour < 12:
            hour += 12
        if period == "中午" and hour < 11:
            hour += 12
        if 0 <= hour <= 23 and 0 <= minute <= 59:
            return hour, minute

    return None


def _extract_deadline(text: str, ref: datetime) -> datetime:
    tod = _extract_time_of_day(text)
    hour, minute = tod if tod is not None else (22, 0)

    # 1. Explicit full date: YYYY-MM-DD / YYYY/MM/DD / YYYY年MM月DD日
    m_full = re.search(r"(\d{4})\s*[-/年]\s*(\d{1,2})\s*[-/月]\s*(\d{1,2})\s*日?", text)
    if m_full:
        try:
            d = date(int(m_full.group(1)), int(m_full.group(2)), int(m_full.group(3)))
            return datetime(d.year, d.month, d.day, hour, minute)
        except ValueError:
            pass

    # 2. Month-day date: MM月DD日 / MM-DD / MM/DD
    m_md = re.search(r"(?<!\d)(\d{1,2})\s*(?:[-/]|月)\s*(\d{1,2})\s*日?(?!\d)", text)
    if m_md:
        month, day = int(m_md.group(1)), int(m_md.group(2))
        year = ref.year
        try:
            d = date(year, month, day)
            if (ref.date() - d).days > 180:
                d = date(year + 1, month, day)
            return datetime(d.year, d.month, d.day, hour, minute)
        except ValueError:
            pass

    # 3. Relative day words
    if "大后天" in text:
        d = ref.date() + timedelta(days=3)
        return datetime(d.year, d.month, d.day, hour, minute)
    if "后天" in text:
        d = ref.date() + timedelta(days=2)
        return datetime(d.year, d.month, d.day, hour, minute)
    if "明天" in text or "明晚" in text:
        d = ref.date() + timedelta(days=1)
        return datetime(d.year, d.month, d.day, hour, minute)
    if "今天" in text or "今晚" in text:
        d = ref.date()
        return datetime(d.year, d.month, d.day, hour, minute)

    # 4. Weekday words: (下周|本周|这周)?(周|星期|礼拜)[一二三四五六日天1-7]
    m_wd = re.search(r"(下周|本周|这周)?\s*(?:周|星期|礼拜)([一二三四五六日天1-7])", text)
    if m_wd:
        prefix = m_wd.group(1) or ""
        target_wd = _WEEKDAY_CHAR_MAP[m_wd.group(2)]
        cur_wd = ref.isoweekday()
        if prefix == "下周":
            delta = (7 - cur_wd) + target_wd
        elif prefix in ("本周", "这周"):
            delta = target_wd - cur_wd
            if delta < 0:
                delta += 7
        else:
            delta = (target_wd - cur_wd) % 7
            if delta == 0 and datetime(ref.year, ref.month, ref.day, hour, minute) <= ref:
                delta = 7
        d = ref.date() + timedelta(days=delta)
        return datetime(d.year, d.month, d.day, hour, minute)

    # Default: ref_time + 3 days at 22:00 (or extracted time)
    d = ref.date() + timedelta(days=3)
    return datetime(d.year, d.month, d.day, hour, minute)


def _extract_estimated_minutes(text: str) -> int:
    total = 0
    m_hour = re.search(r"(\d+)\s*(?:个)?小时", text)
    m_min = re.search(r"(\d+)\s*分钟", text)
    if m_hour:
        total += int(m_hour.group(1)) * 60
    if m_min:
        total += int(m_min.group(1))
    return total if total > 0 else 120


def _extract_title(text: str) -> str:
    cleaned = text.strip()
    patterns = (
        r"^(?:请)?(?:帮我)?(?:安排|记录|添加|提醒我)?\s*",
        r"(?:\d{4}\s*[-/年]\s*)?\d{1,2}\s*[-/月]\s*\d{1,2}\s*日?",
        r"(?:下周|本周|这周)?\s*(?:周|星期|礼拜)[一二三四五六日天1-7]",
        r"(?:大后天|后天|明天|明晚|今天|今晚)",
        r"(?:上午|早上|中午|下午|晚上|今晚)?\s*\d{1,2}\s*[:：]\s*\d{2}",
        r"(?:上午|早上|中午|下午|晚上|今晚)?\s*\d{1,2}\s*[点时](?:\s*\d{1,2}\s*分?)?",
        r"(?:之?前|截止|之前|左右|大概|大约|预计|需要|耗时|约)",
        r"\d+\s*(?:个)?小时(?:\d+\s*分钟)?",
        r"\d+\s*分钟",
    )
    for pat in patterns:
        cleaned = re.sub(pat, " ", cleaned)
    cleaned = re.sub(r"[，,。；;！!？?\s]+", " ", cleaned).strip()
    if len(cleaned) >= 2:
        return cleaned[:150]
    return text.strip()[:150]


def extract_ddl_from_text(
    raw_text: str,
    ref_time: datetime | None = None,
) -> dict[str, Any]:
    """Extract structured DDL task metadata from natural language text."""
    text = (raw_text or "").strip()
    if not text:
        return {"valid": False, "tasks": []}

    ref = _to_naive_dt(ref_time) if ref_time is not None else datetime.now()
    deadline = _extract_deadline(text, ref)
    estimated_minutes = _extract_estimated_minutes(text)
    high_keywords = ("紧急", "重要", "大作业", "课程设计", "报告")
    priority = "HIGH" if any(kw in text for kw in high_keywords) else "MEDIUM"
    title = _extract_title(text)

    return {
        "valid": True,
        "tasks": [
            {
                "title": title,
                "deadline": deadline.isoformat(),
                "estimated_minutes": estimated_minutes,
                "priority": priority,
                "description": text[:500],
            }
        ],
    }
