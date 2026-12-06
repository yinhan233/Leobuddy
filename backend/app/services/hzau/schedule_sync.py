from __future__ import annotations

import re
from typing import Any

from sqlalchemy.orm import Session

from app.db.models import Course
from app.schemas.dto import HzauCourseDTO


def write_synced_courses(
    db: Session, user_id: int, result: dict[str, Any], *, replace: bool = True
) -> None:
    if result.get("sync_error"):
        return

    semester = result["semester"]
    if replace:
        db.query(Course).filter(Course.user_id == user_id, Course.semester == semester).delete()
    seen = set()
    for course in db.query(Course).filter(Course.user_id == user_id, Course.semester == semester):
        seen.add((course.course_name, course.location, course.day_of_week, course.section_start,
                  course.section_end, course.start_week, course.end_week, course.week_type))

    for course in result["courses"]:
        for start, end, week_type in _course_weeks(course):
            key = (course.name, course.location, course.day_of_week, course.section_start,
                   course.section_end, start, end, week_type)
            if key in seen:
                continue
            db.add(Course(
                user_id=user_id, semester=semester, course_name=course.name,
                teacher=course.instructor, location=course.location, day_of_week=course.day_of_week,
                section_start=course.section_start, section_end=course.section_end,
                start_week=start, end_week=end, week_type=week_type,
            ))
            seen.add(key)


def _course_weeks(course: HzauCourseDTO) -> list[tuple[int, int, str]]:
    weeks = []
    for part in re.split(r"[,，、]", course.week_range):
        match = re.search(r"(\d{1,2})(?:\s*[-–－~至]\s*(\d{1,2}))?", part)
        if match:
            first, last = int(match[1]), int(match[2] or match[1])
            kind = "ODD" if "单" in part else "EVEN" if "双" in part else "ALL"
            weeks.append((first, last, kind))
    return weeks or [(1, 18, "ALL")]
