from __future__ import annotations

import os
from datetime import datetime, timedelta

from fastapi.testclient import TestClient

os.environ.setdefault("DATABASE_URL", "sqlite:///./data/test_leobuddy.db")

from app.main import app  # noqa: E402


def test_full_backend_workflow():
    with TestClient(app) as client:
        # 1. Health check
        r = client.get("/health")
        assert r.status_code == 200
        assert r.json()["status"] == "ok"

        # 2. Demo login & profile
        r = client.post("/api/auth/demo-login", json={"preset_role": "cs_junior_2024"})
        assert r.status_code == 200
        token = r.json()["access_token"]
        headers = {"Authorization": f"Bearer {token}"}

        r = client.get("/api/auth/me", headers=headers)
        assert r.status_code == 200
        assert r.json()["student_no"] == "2024317220001"

        # 3. HZAU campus query endpoints (grades, exams, empty-rooms, campus-run)
        r = client.get("/api/hzau/grades")
        assert r.status_code == 200
        assert r.json()["weighted_gpa"] > 0
        assert len(r.json()["grades"]) > 0

        r = client.get("/api/hzau/exams")
        assert r.status_code == 200
        assert len(r.json()["exams"]) > 0

        r = client.get("/api/hzau/empty-rooms", params={"building": "三综"})
        assert r.status_code == 200
        assert len(r.json()["rooms"]) >= 1

        r = client.get("/api/hzau/campus-run", headers=headers)
        assert r.status_code == 200
        assert r.json()["target_km"] > 0

        # 4. Universal AI tool discovery & invocation
        r = client.get("/api/tools/schemas")
        assert r.status_code == 200
        tool_names = [t["function"]["name"] for t in r.json()["tools"]]
        assert "campus_scores" in tool_names or "hzau_query_grades" in tool_names
        assert "campus_exams" in tool_names or "hzau_query_exams" in tool_names
        assert "campus_southlake_run" in tool_names or "hzau_query_campus_run" in tool_names

        r = client.post(
            "/api/tools/invoke",
            headers=headers,
            json={"tool_name": "campus_payment_entries", "arguments": {}},
        )
        assert r.status_code == 200
        assert r.json()["ok"] is True
        assert "entries" in r.json()["result"]

        # 5. Schedule & DDL lifecycle
        r = client.get("/api/schedule/weekly", headers=headers, params={"week_no": 14})
        assert r.status_code == 200
        assert len(r.json()["courses"]) >= 1

        deadline = (datetime.now() + timedelta(days=3)).isoformat()
        r = client.post(
            "/api/schedule/tasks",
            headers=headers,
            json={
                "title": "操作系统实验报告",
                "course_name": "操作系统",
                "deadline": deadline,
                "estimated_minutes": 120,
                "priority": "HIGH",
            },
        )
        assert r.status_code == 200
        task_id = r.json()["task_id"]

        r = client.patch(f"/api/schedule/tasks/{task_id}/status", headers=headers, json={"status": "DONE"})
        assert r.status_code == 200
        assert r.json()["status"] == "DONE"

        # 6. Memory CRUD (use non-conflicting goal so Demo study-location habit stays intact)
        r = client.post(
            "/api/memories",
            headers=headers,
            json={"category": "GOAL", "content": "本月完成六级真题刷题计划"},
        )
        assert r.status_code == 200
        mem_id = r.json()["memory_id"]

        r = client.put(
            f"/api/memories/{mem_id}",
            headers=headers,
            json={"category": "GOAL", "content": "本月完成六级真题与听力冲刺"},
        )
        assert r.status_code == 200
        assert "听力冲刺" in r.json()["content"]

        r = client.delete(f"/api/memories/{mem_id}", headers=headers)
        assert r.status_code == 200

        # 7. Chat SSE stream (LangGraph + tools)
        r = client.post(
            "/api/chat/stream",
            headers=headers,
            json={"prompt": "帮我查一下华农本科生缓考申请流程"},
        )
        assert r.status_code == 200
        assert "event: citations" in r.text
        assert "event: done" in r.text
