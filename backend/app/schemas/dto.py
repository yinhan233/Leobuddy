from __future__ import annotations

from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, Field


# -------------------- Auth DTOs --------------------

class LoginRequest(BaseModel):
    student_no: str = Field(..., min_length=1, max_length=32)
    password: str = Field(..., min_length=6, max_length=128)


class DemoLoginRequest(BaseModel):
    preset_role: str = Field(default="cs_junior_2024")


class UserProfileResponse(BaseModel):
    user_id: int
    student_no: str
    username: str
    college: str | None = None
    major_grade: str | None = None
    is_demo: bool = False
    memory_count: int = 0
    document_count: int = 0


class AuthTokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserProfileResponse


# -------------------- HZAU Campus Service DTOs --------------------

class HzauLoginInitResponse(BaseModel):
    session_id: str
    captcha_required: bool
    captcha_image_b64: str | None = None
    portal_target: str


class HzauLoginSyncRequest(BaseModel):
    username: str
    password: str
    session_id: str = ""
    captcha: str = ""
    replace_existing: bool = True


class HzauCourseDTO(BaseModel):
    id: str
    name: str
    day_of_week: int = Field(..., ge=1, le=7)
    section_start: int = Field(default=1, ge=1, le=12)
    section_end: int = Field(default=2, ge=1, le=12)
    start_time: str
    end_time: str
    location: str
    instructor: str = ""
    week_range: str = "1-18周"
    note: str = ""


class HzauGradeDTO(BaseModel):
    course_name: str
    credit: float
    score: str
    gpa: float
    course_type: str = ""
    academic_year: str = ""
    semester: str = ""


class HzauGradesResponse(BaseModel):
    source: str
    academic_year: str
    semester: str
    weighted_gpa: float
    total_credits: float
    grades: list[HzauGradeDTO]


class HzauExamDTO(BaseModel):
    course_name: str
    exam_time: str
    location: str
    seat_no: str = ""
    exam_name: str = ""
    exam_mode: str = ""


class HzauExamsResponse(BaseModel):
    source: str
    academic_year: str
    semester: str
    exams: list[HzauExamDTO]


class HzauEmptyRoomDTO(BaseModel):
    room_name: str
    building: str
    room_type: str = ""
    seats: int = 0


class HzauEmptyRoomsResponse(BaseModel):
    source: str
    day_of_week: int
    section: str
    rooms: list[HzauEmptyRoomDTO]


class CampusRunRecordDTO(BaseModel):
    run_date: str
    distance_km: float
    duration_min: int
    pace: str
    valid: bool = True
    area: str = "狮子山环线"


class CampusRunSummaryResponse(BaseModel):
    source: str
    semester: str
    target_km: float
    completed_km: float
    remaining_km: float
    target_runs: int
    completed_runs: int
    progress_percent: float
    recent_records: list[CampusRunRecordDTO]


# -------------------- Schedule & DDL DTOs --------------------

class ScheduleSyncRequest(BaseModel):
    mode: Literal["MOCK", "COOKIE", "CAS"] = "MOCK"
    semester: str = "2026-2027-1"
    cookie_str: str = ""
    hzau_session_id: str = ""


class DDLTaskCreateRequest(BaseModel):
    title: str = Field(..., min_length=1, max_length=150)
    course_name: str | None = None
    description: str | None = None
    deadline: datetime
    estimated_minutes: int = Field(default=60, ge=15, le=2400)
    priority: Literal["HIGH", "MEDIUM", "LOW"] = "MEDIUM"


class DDLTaskStatusPatch(BaseModel):
    status: Literal["TODO", "SCHEDULED", "DONE", "OVERDUE"] = "DONE"


class StudyBlockInput(BaseModel):
    sub_title: str
    start_time: datetime
    end_time: datetime
    suggested_location: str | None = "第三综合楼"
    plan_reason: str | None = None


class PlanConfirmRequest(BaseModel):
    plan_id: str
    task_id: int | None = None
    task_data: DDLTaskCreateRequest
    blocks: list[StudyBlockInput]


# -------------------- Memory DTOs --------------------

class MemoryCreateRequest(BaseModel):
    category: Literal["PROFILE", "HABIT", "GOAL"] = "HABIT"
    content: str = Field(..., min_length=1, max_length=200)
    expires_at: datetime | None = None


class MemoryUpdateRequest(BaseModel):
    category: Literal["PROFILE", "HABIT", "GOAL"]
    content: str = Field(..., min_length=1, max_length=200)
    expires_at: datetime | None = None


class MemoryResponse(BaseModel):
    memory_id: int
    category: str
    content: str
    source_type: str
    updated_at: datetime
    expires_at: datetime | None = None
    is_expired: bool = False


# -------------------- Chat & Tool Calling DTOs --------------------

class ChatStreamRequest(BaseModel):
    session_id: str | None = None
    prompt: str = Field(..., min_length=1, max_length=4000)
    image_id: str | None = None


class ToolInvokeRequest(BaseModel):
    tool_name: str
    arguments: dict[str, Any] = Field(default_factory=dict)


class ToolInvokeResponse(BaseModel):
    tool_name: str
    ok: bool
    result: dict[str, Any]
