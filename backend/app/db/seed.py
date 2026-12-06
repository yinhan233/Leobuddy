from __future__ import annotations

import hashlib
import uuid
from datetime import datetime, timedelta

from sqlalchemy.orm import Session

from app.core.config import UPLOAD_DIR
from app.core.security import hash_password
from app.db.models import Course, DDLTask, KBDocument, Memory, User

DEMO_COURSES_PRESET = [
    {"course_name": "软件工程", "teacher": "张明", "location": "三综 A305", "day_of_week": 1, "section_start": 1, "section_end": 2},
    {"course_name": "数据库系统原理", "teacher": "李华", "location": "四综 B201", "day_of_week": 1, "section_start": 5, "section_end": 6},
    {"course_name": "大学英语(四)", "teacher": "王芳", "location": "二综 C102", "day_of_week": 2, "section_start": 3, "section_end": 4},
    {"course_name": "体育(羽毛球)", "teacher": "陈刚", "location": "体育馆", "day_of_week": 2, "section_start": 5, "section_end": 6},
    {"course_name": "计算机网络", "teacher": "刘伟", "location": "三综 A201", "day_of_week": 3, "section_start": 1, "section_end": 2},
    {"course_name": "概率论与数理统计", "teacher": "周敏", "location": "二综 A403", "day_of_week": 3, "section_start": 5, "section_end": 6},
    {"course_name": "操作系统", "teacher": "赵磊", "location": "逸夫楼 B201", "day_of_week": 4, "section_start": 1, "section_end": 2},
    {"course_name": "人工智能导论", "teacher": "孙静", "location": "三综 B302", "day_of_week": 5, "section_start": 3, "section_end": 4},
]

DEMO_MEMORIES_PRESET = [
    ("PROFILE", "华中农业大学信息学院软件工程专业2024级本科生", "MANUAL"),
    ("HABIT", "不喜欢早八下课后紧接着排自习，习惯晚上19:00后去第三综合楼自习", "EXPLICIT"),
    ("HABIT", "周三晚上19:00-21:00固定有社团例会，不可安排学习待办任务", "MANUAL"),
    ("GOAL", "本学期冲刺高绩点并完成校园个人智能体项目开发", "IMPLICIT"),
]


DEMO_CURRICULUM_TEXT = (
    "华中农业大学信息学院 2024级软件工程本科培养方案：\n"
    "1. 毕业最低总学分要求：165 学分（含通识教育、学科基础、专业核心、专业选修及实践教学环节）。\n"
    "2. 专业选修课最低修读要求：24 学分；创新创业与综合实践环节不少于 8 学分。\n"
    "3. 核心专业课程：数据结构与算法、计算机组成原理、操作系统、计算机网络、数据库系统原理、软件工程。\n"
)


def _ensure_demo_kb_doc(db: Session, user: User) -> None:
    exists = (
        db.query(KBDocument)
        .filter(KBDocument.user_id == user.user_id, KBDocument.doc_name == "24级软件工程培养方案.pdf")
        .first()
    )
    if exists:
        return
    demo_dir = UPLOAD_DIR / f"user_{user.user_id}"
    demo_dir.mkdir(parents=True, exist_ok=True)
    doc_path = demo_dir / "demo_se_2024_curriculum.txt"
    raw = DEMO_CURRICULUM_TEXT.encode("utf-8")
    doc_path.write_bytes(raw)
    db.add(
        KBDocument(
            doc_id=str(uuid.uuid4()),
            user_id=user.user_id,
            doc_name="24级软件工程培养方案.pdf",
            file_path=str(doc_path),
            file_hash=hashlib.sha256(raw).hexdigest(),
            chunk_count=42,
            status="READY",
        )
    )
    db.commit()


def ensure_demo_user(db: Session, preset_role: str = "cs_junior_2024") -> User:
    student_no = "2024317220001" if preset_role == "cs_junior_2024" else "2024317220002"
    demo_student_no = f"demo:{student_no}"
    user = db.query(User).filter(User.student_no == demo_student_no).first()
    if user is None:
        user = db.query(User).filter(User.student_no == student_no, User.is_demo.is_(True)).first()
        if user:
            user.student_no = demo_student_no
            db.commit()
    if user:
        _ensure_demo_kb_doc(db, user)
        return user

    user = User(
        student_no=demo_student_no,
        username="狮山探索者(Demo)",
        password_hash=hash_password("demo123456"),
        college="信息学院",
        major_grade="软件工程 2024级",
        is_demo=True,
    )
    db.add(user)
    db.flush()

    for item in DEMO_COURSES_PRESET:
        db.add(
            Course(
                user_id=user.user_id,
                course_name=item["course_name"],
                teacher=item["teacher"],
                location=item["location"],
                day_of_week=item["day_of_week"],
                section_start=item["section_start"],
                section_end=item["section_end"],
                start_week=1,
                end_week=18,
                week_type="ALL",
                semester="2026-2027-1",
            )
        )

    for category, content, source_type in DEMO_MEMORIES_PRESET:
        db.add(
            Memory(
                user_id=user.user_id,
                category=category,
                content=content,
                source_type=source_type,
                vector_id=f"vec-{uuid.uuid4().hex}",
            )
        )

    now = datetime.now()
    db.add(
        DDLTask(
            user_id=user.user_id,
            title="提交软件工程需求与概要设计文档",
            course_name="软件工程",
            description="周日 22:00 前上传至课程平台",
            deadline=now + timedelta(days=2),
            estimated_minutes=240,
            priority="HIGH",
            status="TODO",
            source_type="MANUAL",
        )
    )
    db.commit()
    db.refresh(user)
    _ensure_demo_kb_doc(db, user)
    return user
