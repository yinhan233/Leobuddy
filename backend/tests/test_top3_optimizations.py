from __future__ import annotations

import os

from fastapi.testclient import TestClient

os.environ.setdefault("DATABASE_URL", "sqlite:///./data/test_leobuddy.db")

from app.main import app  # noqa: E402


def _login(client: TestClient, student_no: str) -> dict[str, str]:
    r = client.post("/api/auth/login", json={"student_no": student_no, "password": "password123"})
    assert r.status_code == 200
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def test_top3_normalizer_synonym_kb_and_multiturn_history():
    # 1. Structured normalizer for Health Cloud & Network raw tables
    from app.services.hzau.normalizer import normalize_health_payload, normalize_network_payload

    raw_health = {
        "title": "stu_ht_score",
        "tables": [[["姓名", "张晨曦", "学号", "2024317220306"], ["当前学年健康测试成绩尚未开放！"]]],
        "html_length": 110949,
    }
    norm_h = normalize_health_payload("test-scores", raw_health)
    assert norm_h["student_name"] == "张晨曦"
    assert norm_h["student_no"] == "2024317220306"
    assert "尚未开放" in norm_h["notice"]

    raw_net = {
        "url": "https://zizhu.hzau.edu.cn/",
        "tables": [[["账户余额", "35.50元"], ["当前套餐", "校园网包月"]]],
        "html_length": 4096,
    }
    norm_n = normalize_network_payload(raw_net)
    assert norm_n["balance"] == "35.50元"
    assert norm_n["package"] == "校园网包月"

    # 2. Graph multi-turn history loader + real-time stream method exist
    from app.agent.graph import LeoBuddyGraph

    assert hasattr(LeoBuddyGraph, "load_recent_history")
    assert hasattr(LeoBuddyGraph, "run_stream")

    with TestClient(app) as client:
        headers = _login(client, "2024317227701")

        # 3. Colloquial synonym query (no exact word '缓考') still matches 第28条
        r_syn = client.get("/api/kb/search", headers=headers, params={"query": "我发烧生病了去不了考场怎么办"})
        assert r_syn.status_code == 200
        assert r_syn.json()["low_confidence"] is False
        assert any("缓考" in c["snippet"] for c in r_syn.json()["citations"])

        # Fictional query MUST STILL return low_confidence=True
        r_fic = client.get("/api/kb/search", headers=headers, params={"query": "开飞机驾照可以加多少保研综测分"})
        assert r_fic.status_code == 200
        assert r_fic.json()["low_confidence"] is True

        # 4. Multi-turn chat preserves history in same session_id
        r1 = client.post("/api/chat/stream", headers=headers, json={"prompt": "华农缓考怎么申请？"})
        assert r1.status_code == 200
        sid = r1.headers["X-Session-Id"]

        r2 = client.post("/api/chat/stream", headers=headers, json={"session_id": sid, "prompt": "需要什么医院证明？"})
        assert r2.status_code == 200
        assert "event: done" in r2.text

        msgs = client.get(f"/api/chat/sessions/{sid}/messages", headers=headers).json()["messages"]
        assert len(msgs) >= 4
