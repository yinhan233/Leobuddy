from __future__ import annotations

from app.schemas.dto import (
    CampusRunRecordDTO,
    CampusRunSummaryResponse,
    HzauCourseDTO,
    HzauEmptyRoomDTO,
    HzauExamDTO,
    HzauGradeDTO,
)

MOCK_COURSES: list[HzauCourseDTO] = [
    HzauCourseDTO(
        id="mock-c1",
        name="软件工程",
        day_of_week=1,
        section_start=1,
        section_end=2,
        start_time="08:00",
        end_time="09:50",
        location="三综 A305",
        instructor="张明",
        week_range="1-16周",
        note="本地标准快照",
    ),
    HzauCourseDTO(
        id="mock-c2",
        name="数据库系统原理",
        day_of_week=1,
        section_start=5,
        section_end=6,
        start_time="14:00",
        end_time="15:50",
        location="四综 B201",
        instructor="李华",
        week_range="1-16周",
        note="本地标准快照",
    ),
    HzauCourseDTO(
        id="mock-c3",
        name="计算机网络",
        day_of_week=3,
        section_start=1,
        section_end=2,
        start_time="08:00",
        end_time="09:50",
        location="三综 A201",
        instructor="刘伟",
        week_range="1-16周",
        note="本地标准快照",
    ),
    HzauCourseDTO(
        id="mock-c4",
        name="操作系统",
        day_of_week=4,
        section_start=1,
        section_end=2,
        start_time="08:00",
        end_time="09:50",
        location="逸夫楼 B201",
        instructor="赵磊",
        week_range="1-16周",
        note="本地标准快照",
    ),
]

MOCK_GRADES: list[HzauGradeDTO] = [
    HzauGradeDTO(course_name="数据结构与算法", credit=4.0, score="93", gpa=4.0, course_type="专业必修", academic_year="2025-2026", semester="2"),
    HzauGradeDTO(course_name="计算机组成原理", credit=3.5, score="88", gpa=3.7, course_type="专业必修", academic_year="2025-2026", semester="2"),
    HzauGradeDTO(course_name="概率论与数理统计", credit=3.0, score="91", gpa=4.0, course_type="学科基础", academic_year="2025-2026", semester="2"),
    HzauGradeDTO(course_name="大学英语(三)", credit=2.0, score="86", gpa=3.7, course_type="通识必修", academic_year="2025-2026", semester="2"),
]

MOCK_EXAMS: list[HzauExamDTO] = [
    HzauExamDTO(course_name="软件工程", exam_time="2026-12-28 08:30-10:30", location="三综 A305", seat_no="18", exam_name="期末考试", exam_mode="闭卷"),
    HzauExamDTO(course_name="数据库系统原理", exam_time="2026-12-30 14:30-16:30", location="四综 B201", seat_no="24", exam_name="期末考试", exam_mode="闭卷"),
    HzauExamDTO(course_name="操作系统", exam_time="2027-01-03 08:30-10:30", location="逸夫楼 B201", seat_no="09", exam_name="期末考试", exam_mode="闭卷"),
]

MOCK_EMPTY_ROOMS: list[HzauEmptyRoomDTO] = [
    HzauEmptyRoomDTO(room_name="三综 A203", building="第三综合楼", room_type="多媒体教室", seats=90),
    HzauEmptyRoomDTO(room_name="三综 B401", building="第三综合楼", room_type="智慧教室", seats=60),
    HzauEmptyRoomDTO(room_name="四综 C105", building="第四综合楼", room_type="多媒体教室", seats=120),
    HzauEmptyRoomDTO(room_name="逸夫楼 A302", building="逸夫楼", room_type="研讨室", seats=45),
]


def get_mock_campus_run_summary(semester: str = "2026-2027-1") -> CampusRunSummaryResponse:
    records = [
        CampusRunRecordDTO(run_date="2026-12-05 20:15", distance_km=2.45, duration_min=14, pace="5'42\"", valid=True, area="东运动场"),
        CampusRunRecordDTO(run_date="2026-12-03 19:40", distance_km=2.20, duration_min=13, pace="5'54\"", valid=True, area="狮子山环线"),
        CampusRunRecordDTO(run_date="2026-11-30 20:05", distance_km=2.60, duration_min=15, pace="5'46\"", valid=True, area="西运动场"),
    ]
    target_km = 60.0
    completed_km = 44.5
    return CampusRunSummaryResponse(
        source="MOCK_CAMPUS_RUN",
        semester=semester,
        target_km=target_km,
        completed_km=completed_km,
        remaining_km=round(max(0.0, target_km - completed_km), 2),
        target_runs=24,
        completed_runs=18,
        progress_percent=round(completed_km / target_km * 100, 1),
        recent_records=records,
    )
