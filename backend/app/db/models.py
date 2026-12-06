from __future__ import annotations

from datetime import datetime
from typing import Any

from sqlalchemy import (
    JSON,
    Boolean,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.core.config import DEEPSEEK_BASE_URL, DEEPSEEK_MODEL
from app.db.database import Base


class User(Base):
    __tablename__ = "users"

    user_id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    student_no: Mapped[str] = mapped_column(String(20), unique=True, nullable=False, index=True)
    username: Mapped[str] = mapped_column(String(50), nullable=False)
    password_hash: Mapped[str] = mapped_column(String(128), nullable=False)
    college: Mapped[str | None] = mapped_column(String(64), nullable=True)
    major_grade: Mapped[str | None] = mapped_column(String(64), nullable=True)
    is_demo: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    created_at: Mapped[datetime] = mapped_column(DateTime, nullable=False, server_default=func.now())

    courses: Mapped[list[Course]] = relationship(back_populates="user", cascade="all, delete-orphan")
    ddl_tasks: Mapped[list[DDLTask]] = relationship(back_populates="user", cascade="all, delete-orphan")
    memories: Mapped[list[Memory]] = relationship(back_populates="user", cascade="all, delete-orphan")
    kb_documents: Mapped[list[KBDocument]] = relationship(back_populates="user", cascade="all, delete-orphan")
    chat_sessions: Mapped[list[ChatSession]] = relationship(back_populates="user", cascade="all, delete-orphan")


class Course(Base):
    __tablename__ = "courses"
    __table_args__ = (Index("idx_course_user_day", "user_id", "day_of_week"),)

    course_id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.user_id", ondelete="CASCADE"), nullable=False)
    course_name: Mapped[str] = mapped_column(String(100), nullable=False)
    teacher: Mapped[str | None] = mapped_column(String(50), nullable=True)
    location: Mapped[str | None] = mapped_column(String(100), nullable=True)
    day_of_week: Mapped[int] = mapped_column(Integer, nullable=False)
    section_start: Mapped[int] = mapped_column(Integer, nullable=False)
    section_end: Mapped[int] = mapped_column(Integer, nullable=False)
    start_week: Mapped[int] = mapped_column(Integer, nullable=False, default=1)
    end_week: Mapped[int] = mapped_column(Integer, nullable=False, default=18)
    week_type: Mapped[str] = mapped_column(String(10), nullable=False, default="ALL")
    semester: Mapped[str] = mapped_column(String(20), nullable=False, default="2026-2027-1")

    user: Mapped[User] = relationship(back_populates="courses")


class DDLTask(Base):
    __tablename__ = "ddl_tasks"
    __table_args__ = (Index("idx_ddl_user_deadline", "user_id", "deadline"),)

    task_id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.user_id", ondelete="CASCADE"), nullable=False)
    title: Mapped[str] = mapped_column(String(150), nullable=False)
    course_name: Mapped[str | None] = mapped_column(String(100), nullable=True)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    deadline: Mapped[datetime] = mapped_column(DateTime, nullable=False)
    estimated_minutes: Mapped[int] = mapped_column(Integer, nullable=False, default=60)
    priority: Mapped[str] = mapped_column(String(16), nullable=False, default="MEDIUM")
    status: Mapped[str] = mapped_column(String(16), nullable=False, default="TODO")
    source_type: Mapped[str] = mapped_column(String(20), nullable=False, default="CHAT_TEXT")
    created_at: Mapped[datetime] = mapped_column(DateTime, nullable=False, server_default=func.now())

    user: Mapped[User] = relationship(back_populates="ddl_tasks")
    time_blocks: Mapped[list[StudyTimeBlock]] = relationship(back_populates="task", cascade="all, delete-orphan")


class StudyTimeBlock(Base):
    __tablename__ = "study_time_blocks"
    __table_args__ = (Index("idx_block_user_time", "user_id", "start_time"),)

    block_id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    task_id: Mapped[int] = mapped_column(Integer, ForeignKey("ddl_tasks.task_id", ondelete="CASCADE"), nullable=False)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.user_id", ondelete="CASCADE"), nullable=False)
    sub_title: Mapped[str] = mapped_column(String(150), nullable=False)
    start_time: Mapped[datetime] = mapped_column(DateTime, nullable=False)
    end_time: Mapped[datetime] = mapped_column(DateTime, nullable=False)
    suggested_location: Mapped[str | None] = mapped_column(String(64), nullable=True)
    plan_reason: Mapped[str | None] = mapped_column(String(255), nullable=True)
    block_status: Mapped[str] = mapped_column(String(16), nullable=False, default="CONFIRMED")

    task: Mapped[DDLTask] = relationship(back_populates="time_blocks")


class Memory(Base):
    __tablename__ = "memories"
    __table_args__ = (Index("idx_mem_user_cat", "user_id", "category"),)

    memory_id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.user_id", ondelete="CASCADE"), nullable=False)
    category: Mapped[str] = mapped_column(String(20), nullable=False)
    content: Mapped[str] = mapped_column(String(500), nullable=False)
    source_type: Mapped[str] = mapped_column(String(20), nullable=False)
    vector_id: Mapped[str] = mapped_column(String(64), unique=True, nullable=False)
    expires_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime, nullable=False, server_default=func.now(), onupdate=func.now()
    )

    user: Mapped[User] = relationship(back_populates="memories")


class KBDocument(Base):
    __tablename__ = "kb_documents"
    __table_args__ = (Index("idx_kb_user_hash", "user_id", "file_hash"),)

    doc_id: Mapped[str] = mapped_column(String(36), primary_key=True)
    user_id: Mapped[int | None] = mapped_column(
        Integer, ForeignKey("users.user_id", ondelete="CASCADE"), nullable=True
    )
    doc_name: Mapped[str] = mapped_column(String(200), nullable=False)
    file_path: Mapped[str] = mapped_column(String(255), nullable=False)
    file_hash: Mapped[str] = mapped_column(String(64), nullable=False)
    chunk_count: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="READY")
    created_at: Mapped[datetime] = mapped_column(DateTime, nullable=False, server_default=func.now())

    user: Mapped[User | None] = relationship(back_populates="kb_documents")


class ChatSession(Base):
    __tablename__ = "chat_sessions"
    __table_args__ = (Index("idx_sess_user_updated", "user_id", "updated_at"),)

    session_id: Mapped[str] = mapped_column(String(36), primary_key=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.user_id", ondelete="CASCADE"), nullable=False)
    title: Mapped[str] = mapped_column(String(100), nullable=False, default="新对话")
    updated_at: Mapped[datetime] = mapped_column(
        DateTime, nullable=False, server_default=func.now(), onupdate=func.now()
    )

    user: Mapped[User] = relationship(back_populates="chat_sessions")
    messages: Mapped[list[ChatMessage]] = relationship(back_populates="session", cascade="all, delete-orphan")


class ChatMessage(Base):
    __tablename__ = "chat_messages"
    __table_args__ = (Index("idx_msg_session", "session_id"),)

    msg_id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    session_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("chat_sessions.session_id", ondelete="CASCADE"), nullable=False
    )
    role: Mapped[str] = mapped_column(String(16), nullable=False)
    content: Mapped[str] = mapped_column(Text, nullable=False)
    image_path: Mapped[str | None] = mapped_column(String(255), nullable=True)
    citations_json: Mapped[list[dict[str, Any]] | None] = mapped_column(JSON, nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, nullable=False, server_default=func.now())

    session: Mapped[ChatSession] = relationship(back_populates="messages")


class UserLLMConfig(Base):
    """用户自带模型 API Key（BYOK）配置表，api_key_encrypted 采用对称加密存储。"""

    __tablename__ = "user_llm_configs"
    __table_args__ = (Index("idx_llm_cfg_user", "user_id"),)

    config_id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(
        Integer, ForeignKey("users.user_id", ondelete="CASCADE"), unique=True, nullable=False
    )
    provider_name: Mapped[str] = mapped_column(String(50), nullable=False, default="deepseek")
    base_url: Mapped[str] = mapped_column(String(255), nullable=False, default=DEEPSEEK_BASE_URL)
    model_name: Mapped[str] = mapped_column(String(100), nullable=False, default=DEEPSEEK_MODEL)
    vlm_model: Mapped[str | None] = mapped_column(String(100), nullable=True)
    api_key_encrypted: Mapped[str] = mapped_column(Text, nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime, nullable=False, server_default=func.now(), onupdate=func.now()
    )


class CampusSubscription(Base):
    """可扩展校园功能个人订阅与绑定表（寝室房间号、校园跑目标、图书提醒等）。"""

    __tablename__ = "campus_subscriptions"
    __table_args__ = (Index("idx_sub_user_feature", "user_id", "feature_key"),)

    sub_id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    user_id: Mapped[int] = mapped_column(Integer, ForeignKey("users.user_id", ondelete="CASCADE"), nullable=False)
    feature_key: Mapped[str] = mapped_column(String(64), nullable=False)
    config_json: Mapped[dict[str, Any]] = mapped_column(JSON, nullable=False, default=dict)
    enabled: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime, nullable=False, server_default=func.now(), onupdate=func.now()
    )
