from __future__ import annotations

import os
import time
from datetime import datetime, timedelta

from fastapi.testclient import TestClient

os.environ.setdefault("DATABASE_URL", "sqlite:///./data/test_leobuddy.db")

from app.main import app  # noqa: E402


def _demo_headers(client: TestClient) -> dict[str, str]:
    r = client.post("/api/auth/demo-login", json={"preset_role": "cs_junior_2024"})
    assert r.status_code == 200
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def test_mcp_stdio_bridge_discovery_and_status():
    with TestClient(app) as client:
        r = client.get("/api/tools/status")
        assert r.status_code == 200
        status_data = r.json()
        assert status_data["transport"] == "stdio"
        assert status_data["external_mcp_connected"] is True
        assert status_data["external_tool_count"] >= 20
        assert status_data["total_tool_count"] >= 30

        r = client.get("/api/tools/schemas")
        assert r.status_code == 200
        names = [t["function"]["name"] for t in r.json()["tools"]]
        # Teammate's real MCP tools must be merged seamlessly with our local personal tools
        assert "campus_bus_routes" in names
        assert "campus_charger_status" in names
        assert "campus_payment_entries" in names
        assert "campus_rag_search" in names
        assert "plan_study_schedule" in names


def test_srs_performance_targets():
    """校验 SRS 第 5.2 节时间特性指标：课表 ≤ 500ms、排程 ≤ 500ms、记忆 CRUD ≤ 300ms。"""
    with TestClient(app) as client:
        headers = _demo_headers(client)

        t0 = time.perf_counter()
        r = client.get("/api/schedule/weekly", headers=headers, params={"week_no": 14})
        weekly_ms = (time.perf_counter() - t0) * 1000
        assert r.status_code == 200
        assert weekly_ms < 500

        deadline = (datetime.now() + timedelta(days=3)).replace(hour=22, minute=0, second=0, microsecond=0)
        t0 = time.perf_counter()
        r = client.post(
            "/api/schedule/plan/preview",
            headers=headers,
            json={
                "title": "性能基准排程测试",
                "deadline": deadline.isoformat(),
                "estimated_minutes": 180,
                "priority": "HIGH",
            },
        )
        plan_ms = (time.perf_counter() - t0) * 1000
        assert r.status_code == 200
        assert plan_ms < 500

        t0 = time.perf_counter()
        r = client.get("/api/memories", headers=headers)
        mem_ms = (time.perf_counter() - t0) * 1000
        assert r.status_code == 200
        assert mem_ms < 300
