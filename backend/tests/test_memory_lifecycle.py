from __future__ import annotations

import json
import os
from datetime import datetime

from fastapi.testclient import TestClient
from sqlalchemy import create_engine, text

os.environ.setdefault("DATABASE_URL", "sqlite:///./data/test_leobuddy.db")

from app.agent import memory_worker
from app.db import database
from app.db.models import Memory, StudyTimeBlock
from app.main import app
from app.services.scheduler import generate_study_plan


def _chat(client: TestClient, headers: dict[str, str], prompt: str) -> tuple[str, list[dict]]:
    response = client.post("/api/chat/stream", headers=headers, json={"prompt": prompt})
    assert response.status_code == 200
    messages = []
    updates = []
    for frame in response.text.strip().split("\n\n"):
        event, data = frame.splitlines()
        payload = json.loads(data.removeprefix("data: "))
        if event == "event: token":
            messages.append(payload["text"])
        if event == "event: memory_updated":
            updates.extend(payload["items"])
    return "".join(messages), updates


def test_chat_memory_expiration_and_future_schedule(monkeypatch):
    now = datetime(2026, 12, 6, 18, 30)

    class Clock(datetime):
        @classmethod
        def now(cls, tz=None):
            return now.replace(tzinfo=tz)

    monkeypatch.setattr(memory_worker, "datetime", Clock)
    with TestClient(app) as client:
        login = client.post("/api/auth/login", json={"student_no": "2026317229901", "password": "local-test-1234"})
        assert login.status_code == 200
        headers = {"Authorization": f"Bearer {login.json()['access_token']}"}
        client.delete("/api/memories/clear-all?confirm=true", headers=headers)

        def list_memories() -> list[dict]:
            response = client.get("/api/memories", headers=headers)
            assert response.status_code == 200
            return response.json()

        def plan(total: int, deadline: str) -> list[dict]:
            response = client.post("/api/schedule/plan/preview", headers=headers, json={
                "title": "复习软件工程", "deadline": deadline, "estimated_minutes": total,
            })
            assert response.status_code == 200
            return response.json()["blocks"]

        _, base = _chat(client, headers, "记住我平时在三综自习")
        _, avoidance = _chat(client, headers, "记住周三晚别排自习")
        _, temporary = _chat(client, headers, "这周先去四综")
        temp_id = temporary[0]["memory_id"]
        assert temporary[0]["expires_at"] == "2026-12-07T00:00:00+08:00"
        assert len(list_memories()) == 3
        assert _chat(client, headers, "今天去二综自习")[1] == []
        assert _chat(client, headers, "记住我平时在三综自习")[1] == []

        blocks = plan(180, "2026-12-07T12:00:00+08:00")
        assert [(b["start_time"][:10], b["suggested_location"]) for b in blocks] == [
            ("2026-12-06", "第四综合楼"),
            ("2026-12-07", "第三综合楼"),
        ]

        now = datetime(2026, 12, 7)
        expired = next(row for row in list_memories() if row["memory_id"] == temp_id)
        assert expired["is_expired"] is True
        reply, _ = _chat(client, headers, "你还记得我常去哪里自习吗？")
        assert "三综" in reply and "四综" not in reply
        queried = client.post("/api/tools/invoke", headers=headers, json={"tool_name": "query_user_memories"})
        assert temp_id not in {item["memory_id"] for item in queried.json()["result"]["memories"]}

        url = f"/api/memories/{temp_id}"
        renewed = client.put(url, headers=headers, json={
            "category": "HABIT", "content": "临时先去四综自习", "expires_at": "2026-12-10T00:00:00+08:00",
        })
        assert renewed.status_code == 200 and renewed.json()["is_expired"] is False
        assert plan(60, "2026-12-09T21:00:00+08:00")[0]["suggested_location"] == "第四综合楼"
        _, forgotten = _chat(client, headers, "忘掉这条临时偏好")
        assert forgotten[0]["action"] == "DELETED" and forgotten[0]["memory_id"] == temp_id
        assert plan(60, "2026-12-09T21:00:00+08:00")[0]["suggested_location"] == "第三综合楼"

        _, edited = _chat(client, headers, "帮我把自习地点改成图书馆")
        assert edited[0]["action"] == "MERGED" and edited[0]["memory_id"] == base[0]["memory_id"]
        active_ids = {row["memory_id"] for row in list_memories()}
        assert active_ids == {base[0]["memory_id"], avoidance[0]["memory_id"]}

        now = datetime(2026, 12, 9, 18, 30)
        assert plan(60, "2026-12-09T21:00:00+08:00") == []


def test_expiry_date_boundaries():
    now = datetime(2026, 12, 6, 18, 30)
    assert memory_worker.parse_expiry("12 月 20 日之前先去四综", now) == datetime(2026, 12, 20)
    assert memory_worker.parse_expiry("到 12 月 20 日先去四综", now) == datetime(2026, 12, 21)
    assert memory_worker.parse_expiry("到 2026-12-20 下午 3:15 前", now) == datetime(2026, 12, 20, 15, 15)
    assert memory_worker.parse_expiry("到下周三晚 8:00 前先去四综", now) == datetime(2026, 12, 9, 20)


def test_split_schedule_slot_uses_its_own_start_time():
    occupied = StudyTimeBlock(
        sub_title="已有学习块", start_time=datetime(2026, 12, 8, 14),
        end_time=datetime(2026, 12, 8, 15), block_status="CONFIRMED",
    )
    memories = [
        Memory(category="HABIT", content="平时在三综自习"),
        Memory(category="HABIT", content="临时去四综自习", expires_at=datetime(2026, 12, 8, 15)),
    ]
    plan = generate_study_plan(
        "复习", datetime(2026, 12, 8, 16), 60, [], [occupied], memories, now=datetime(2026, 12, 8, 13, 30),
    )
    assert plan["blocks"][0]["start_time"] == "2026-12-08T15:00:00"
    assert plan["blocks"][0]["suggested_location"] == "第三综合楼"


def test_existing_rows_survive_expiry_column_upgrade(monkeypatch, tmp_path):
    engine = create_engine(f"sqlite:///{tmp_path / 'legacy.db'}")
    monkeypatch.setattr(database, "engine", engine)
    database.Base.metadata.create_all(bind=engine)
    with engine.begin() as connection:
        connection.exec_driver_sql("ALTER TABLE memories DROP COLUMN expires_at")
        connection.execute(text("""
            INSERT INTO memories(user_id, category, content, source_type, vector_id)
            VALUES(1, 'HABIT', '我平时在三综自习', 'MANUAL', 'legacy-id')
        """))

    database.init_db()
    database.init_db()
    with engine.connect() as connection:
        row = connection.execute(text("SELECT content, expires_at FROM memories")).one()
        assert row == ("我平时在三综自习", None)
    engine.dispose()
