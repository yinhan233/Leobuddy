from __future__ import annotations

import os
from datetime import datetime, timedelta

from fastapi.testclient import TestClient

os.environ.setdefault("DATABASE_URL", "sqlite:///./data/test_leobuddy.db")

from app.main import app  # noqa: E402


def _demo_headers(client: TestClient) -> dict[str, str]:
    r = client.post("/api/auth/demo-login", json={"preset_role": "cs_junior_2024"})
    assert r.status_code == 200
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def test_scheduler_zero_conflict_and_preference_planning():
    with TestClient(app) as client:
        headers = _demo_headers(client)

        # 1. Preview preference-aware schedule for a 4-hour task
        deadline = (datetime.now() + timedelta(days=3)).replace(hour=22, minute=0, second=0, microsecond=0)
        r = client.post(
            "/api/schedule/plan/preview",
            headers=headers,
            json={
                "title": "操作系统课程设计报告",
                "course_name": "操作系统",
                "deadline": deadline.isoformat(),
                "estimated_minutes": 240,
                "priority": "HIGH",
            },
        )
        assert r.status_code == 200
        plan = r.json()
        assert plan["conflict_warning"] is False
        assert len(plan["blocks"]) >= 2
        # Demo memory prefers 第三综合楼
        assert any("第三综合楼" in (b.get("suggested_location") or "") for b in plan["blocks"])

        # 2. Confirming a block that overlaps Monday 1-2 section (08:00-09:50) MUST be rejected with 409
        # Find next Monday
        now = datetime.now()
        days_to_mon = (7 - now.weekday()) % 7 or 7
        next_mon = (now + timedelta(days=days_to_mon)).replace(hour=8, minute=30, second=0, microsecond=0)
        r = client.post(
            "/api/schedule/plan/confirm",
            headers=headers,
            json={
                "plan_id": "plan-conflict-test",
                "task_data": {
                    "title": "冲突测试任务",
                    "deadline": (next_mon + timedelta(days=1)).isoformat(),
                    "estimated_minutes": 60,
                    "priority": "HIGH",
                },
                "blocks": [
                    {
                        "sub_title": "故意撞课的时间块",
                        "start_time": next_mon.isoformat(),
                        "end_time": (next_mon + timedelta(hours=1)).isoformat(),
                        "suggested_location": "第三综合楼",
                    }
                ],
            },
        )
        assert r.status_code == 409
        assert "冲突" in r.json()["detail"]

        # 3. Impossible 20-hour task due in 4 hours triggers conflict_warning=True
        tight_deadline = datetime.now() + timedelta(hours=4)
        r = client.post(
            "/api/schedule/plan/preview",
            headers=headers,
            json={
                "title": "极限20小时深度学习实验",
                "deadline": tight_deadline.isoformat(),
                "estimated_minutes": 1200,
                "priority": "HIGH",
            },
        )
        assert r.status_code == 200
        assert r.json()["conflict_warning"] is True
        assert r.json()["shortfall_minutes"] > 0


def test_kb_dual_layer_isolation_and_anti_hallucination():
    with TestClient(app) as client:
        headers_a = _demo_headers(client)

        # User A uploads private curriculum doc
        doc_content = "2024级软件工程本科培养方案：毕业最低总学分为 165 学分，专业选修课至少 24 学分。".encode("utf-8")
        r = client.post(
            "/api/kb/upload",
            headers=headers_a,
            files={"file": ("软工24级培养方案.txt", doc_content, "text/plain")},
        )
        assert r.status_code == 200

        # User A searches both public policy (缓考) and private doc (毕业最低总学分)
        r = client.get("/api/kb/search", headers=headers_a, params={"query": "华农本科生缓考申请流程"})
        assert r.status_code == 200
        assert r.json()["low_confidence"] is False
        assert len(r.json()["citations"]) >= 1

        r = client.get("/api/kb/search", headers=headers_a, params={"query": "软件工程培养方案毕业最低总学分"})
        assert r.status_code == 200
        assert r.json()["low_confidence"] is False
        assert any("165" in c["snippet"] for c in r.json()["citations"])

        # User B must NOT see User A's private document
        r_b = client.post("/api/auth/login", json={"student_no": "2024317220099", "password": "password123"})
        assert r_b.status_code == 200
        headers_b = {"Authorization": f"Bearer {r_b.json()['access_token']}"}

        r = client.get("/api/kb/search", headers=headers_b, params={"query": "165 学分 专业选修课"})
        assert r.status_code == 200
        assert not any("165" in c["snippet"] for c in r.json()["citations"])

        # Unrelated fictional policy must return low_confidence=True (anti-hallucination)
        r = client.get("/api/kb/search", headers=headers_a, params={"query": "开飞机驾照可以加多少保研综测分"})
        assert r.status_code == 200
        assert r.json()["low_confidence"] is True


def test_memory_implicit_extraction_and_conflict_overwrite():
    with TestClient(app) as client:
        r_u = client.post("/api/auth/login", json={"student_no": "2025317220088", "password": "password123"})
        assert r_u.status_code == 200
        headers = {"Authorization": f"Bearer {r_u.json()['access_token']}"}

        # Seed study location habit
        r = client.post("/api/memories", headers=headers, json={"category": "HABIT", "content": "平时习惯去图书馆二楼自习"})
        assert r.status_code == 200

        # Conflicting study location update via tool must overwrite instead of duplicating
        r = client.post(
            "/api/tools/invoke",
            headers=headers,
            json={
                "tool_name": "upsert_user_memory",
                "arguments": {
                    "category": "HABIT",
                    "content": "现在改去第四综合楼自习了，不去图书馆了",
                    "source_type": "EXPLICIT",
                },
            },
        )
        assert r.status_code == 200
        assert r.json()["result"]["action"] == "MERGED"

        mems = client.get("/api/memories", headers=headers, params={"category": "HABIT"}).json()
        study_loc_mems = [m for m in mems if "自习" in m["content"]]
        assert len(study_loc_mems) == 1
        assert "第四综合楼" in study_loc_mems[0]["content"]

        # Implicit memory extraction helper extracts college/major from normal dialogue
        from app.agent.memory_worker import extract_implicit_memories_from_text

        facts = extract_implicit_memories_from_text("我是植科院2025级农学专业的，请问大二转专业有什么要求？")
        assert any(cat == "PROFILE" and "植科院" in txt for cat, txt in facts)
