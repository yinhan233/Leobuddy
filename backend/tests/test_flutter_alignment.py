from __future__ import annotations

import os
from datetime import datetime, timedelta

from fastapi.testclient import TestClient

os.environ.setdefault("DATABASE_URL", "sqlite:///./data/test_leobuddy.db")

from app.main import app  # noqa: E402


def test_flutter_4_step_reserved_contracts():
    with TestClient(app) as client:
        # Step 1: Demo login seeds courses, 4 memories, AND preloaded curriculum doc
        r = client.post("/api/auth/demo-login", json={"preset_role": "cs_junior_2024"})
        assert r.status_code == 200
        headers = {"Authorization": f"Bearer {r.json()['access_token']}"}
        assert r.json()["user"]["document_count"] >= 1

        docs = client.get("/api/kb/documents", headers=headers).json()["documents"]
        assert any("软件工程培养方案" in d["doc_name"] and d["chunk_count"] >= 1 for d in docs)

        # Step 2: Chat SSE emits tool_call with duration_ms
        r_chat = client.post(
            "/api/chat/stream",
            headers=headers,
            json={"prompt": "华农本科生缓考申请流程是什么？请查询校规知识库"},
        )
        assert r_chat.status_code == 200
        assert "duration_ms" in r_chat.text
        assert "event: citations" in r_chat.text

        # Step 3: Weekly schedule returns week dates, section_timings, avoidance_blocks, conflict_summary
        r_wk = client.get("/api/schedule/weekly", headers=headers, params={"week_no": 14})
        assert r_wk.status_code == 200
        wk = r_wk.json()
        assert "week_start_date" in wk and "week_end_date" in wk
        assert len(wk["section_timings"]) == 12
        assert any("社团例会" in a["title"] and a["day_of_week"] == 3 for a in wk["avoidance_blocks"])
        assert wk["conflict_summary"]["has_conflict"] is False

        # Step 3: Reserve PATCH /api/schedule/blocks/{block_id} (微调时段) & DELETE /api/schedule/tasks/{task_id}
        now = datetime.now()
        # Pick Sunday 19:00-21:00 (no fixed courses on Sunday in Demo timetable)
        days_to_sun = (6 - now.weekday()) % 7 or 7
        sun_evening = (now + timedelta(days=days_to_sun)).replace(hour=19, minute=0, second=0, microsecond=0)
        r_conf = client.post(
            "/api/schedule/plan/confirm",
            headers=headers,
            json={
                "plan_id": "plan-flutter-tweak",
                "task_data": {
                    "title": "微调测试任务",
                    "deadline": (sun_evening + timedelta(days=1)).isoformat(),
                    "estimated_minutes": 120,
                    "priority": "MEDIUM",
                },
                "blocks": [
                    {
                        "sub_title": "阶段1",
                        "start_time": sun_evening.isoformat(),
                        "end_time": (sun_evening + timedelta(hours=2)).isoformat(),
                        "suggested_location": "第三综合楼",
                    }
                ],
            },
        )
        assert r_conf.status_code == 200
        block_id = r_conf.json()["block_ids"][0]
        task_id = r_conf.json()["task_id"]

        r_patch = client.patch(
            f"/api/schedule/blocks/{block_id}",
            headers=headers,
            json={
                "start_time": (sun_evening - timedelta(hours=3)).isoformat(),
                "end_time": (sun_evening - timedelta(hours=1)).isoformat(),
                "suggested_location": "第四综合楼",
            },
        )
        assert r_patch.status_code == 200
        assert r_patch.json()["suggested_location"] == "第四综合楼"

        r_del_task = client.delete(f"/api/schedule/tasks/{task_id}", headers=headers)
        assert r_del_task.status_code == 200
        assert r_del_task.json()["deleted"] is True

        # Step 4: MemoryHub dynamic counts GET /api/memories/stats
        r_stats = client.get("/api/memories/stats", headers=headers)
        assert r_stats.status_code == 200
        st = r_stats.json()
        assert st["ALL"] == st["PROFILE"] + st["HABIT"] + st["GOAL"]
        assert st["ALL"] >= 4
