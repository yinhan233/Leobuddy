from __future__ import annotations

import os
from pathlib import Path

from fastapi.testclient import TestClient

os.environ.setdefault("DATABASE_URL", "sqlite:///./data/test_leobuddy.db")

from app.main import app  # noqa: E402


def _login(client: TestClient, student_no: str) -> dict[str, str]:
    r = client.post("/api/auth/login", json={"student_no": student_no, "password": "password123"})
    assert r.status_code == 200
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def test_chat_session_delete_and_cross_user_isolation():
    with TestClient(app) as client:
        h_a = _login(client, "2024317228801")
        h_b = _login(client, "2024317228802")

        r = client.post("/api/chat/stream", headers=h_a, json={"prompt": "你好，帮我记住今天要写实验报告"})
        assert r.status_code == 200
        sess_id = r.headers["X-Session-Id"]

        # User B must NOT be able to delete User A's session
        r_forbid = client.delete(f"/api/chat/sessions/{sess_id}", headers=h_b)
        assert r_forbid.status_code == 404

        # User A deletes own session
        r_del = client.delete(f"/api/chat/sessions/{sess_id}", headers=h_a)
        assert r_del.status_code == 200
        assert r_del.json()["deleted"] is True

        # Messages endpoint now returns 404
        r_msgs = client.get(f"/api/chat/sessions/{sess_id}/messages", headers=h_a)
        assert r_msgs.status_code == 404


def test_kb_document_delete_and_cross_user_isolation():
    with TestClient(app) as client:
        h_a = _login(client, "2024317228803")
        h_b = _login(client, "2024317228804")

        content = "测试私有文档：人工智能实验室周报提交规范（唯一标识码 LAB-9981）。".encode("utf-8")
        r_up = client.post("/api/kb/upload", headers=h_a, files={"file": ("lab_rule.txt", content, "text/plain")})
        assert r_up.status_code == 200
        doc_id = r_up.json()["doc_id"]

        # User B cannot delete User A's document
        r_forbid = client.delete(f"/api/kb/documents/{doc_id}", headers=h_b)
        assert r_forbid.status_code == 404

        # User A deletes own document
        r_del = client.delete(f"/api/kb/documents/{doc_id}", headers=h_a)
        assert r_del.status_code == 200
        assert r_del.json()["deleted"] is True

        # Document no longer appears in search
        r_s = client.get("/api/kb/search", headers=h_a, params={"query": "LAB-9981 实验室周报"})
        assert r_s.status_code == 200
        assert not any("LAB-9981" in c["snippet"] for c in r_s.json()["citations"])


def test_public_kb_directory_markdown_loading_and_alembic_present():
    with TestClient(app) as client:
        h_a = _login(client, "2024317228805")
        # Query topic present in backend/public_kb/*.md (推免保研 / 学分绩 GPA 折算)
        r = client.get("/api/kb/search", headers=h_a, params={"query": "华农本科生推免保研基本条件与综测"})
        assert r.status_code == 200
        assert r.json()["low_confidence"] is False
        assert any("推免" in c["snippet"] or "保研" in c["snippet"] for c in r.json()["citations"])

    backend_root = Path(__file__).resolve().parents[1]
    assert (backend_root / "alembic.ini").exists()
    assert (backend_root / "alembic" / "env.py").exists()
    assert (backend_root / "FRONTEND_API_GUIDE.md").exists()
