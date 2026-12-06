from __future__ import annotations

import os
from datetime import datetime, timedelta

from fastapi.testclient import TestClient

os.environ.setdefault("DATABASE_URL", "sqlite:///./data/test_leobuddy.db")

from app.main import app  # noqa: E402


def _fresh_user_headers(client: TestClient, student_no: str) -> dict[str, str]:
    r = client.post("/api/auth/login", json={"student_no": student_no, "password": "password123"})
    assert r.status_code == 200
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def test_dorm_power_requires_binding_no_fake_default_room():
    with TestClient(app) as client:
        headers = _fresh_user_headers(client, "2024317229901")
        # User has NOT bound any dorm room yet: must NOT fabricate 荟园6栋 312!
        r = client.get("/api/hzau/dorm-power", headers=headers)
        assert r.status_code == 400
        assert "绑定" in r.json()["detail"] or "寝室" in r.json()["detail"]


def test_southlake_and_health_cloud_endpoints_are_separated():
    with TestClient(app) as client:
        headers = _fresh_user_headers(client, "2024317229902")
        # Both routes must exist as distinct endpoints (even if external network/login returns structured 200 or 502)
        r_sl = client.get("/api/hzau/southlake-run", headers=headers)
        assert r_sl.status_code != 404

        for metric in ("test-scores", "pe-scores", "lake-run", "test-orders"):
            r_hc = client.get(f"/api/hzau/health/{metric}", headers=headers)
            assert r_hc.status_code != 404


def test_tool_registry_deduplicates_mock_campus_tools_in_stdio_mode():
    with TestClient(app) as client:
        r = client.get("/api/tools/status")
        assert r.status_code == 200
        st = r.json()
        assert st["external_mcp_connected"] is True

        r = client.get("/api/tools/schemas")
        names = [t["function"]["name"] for t in r.json()["tools"]]
        # Teammate's real campus_* tools present
        assert "campus_scores" in names
        assert "campus_southlake_run" in names
        assert "campus_health_lake_run" in names
        assert "campus_dorm_power_value" in names
        assert "campus_library_search" in names
        # Personal efficiency tools present
        assert "campus_rag_search" in names
        assert "plan_study_schedule" in names
        assert "upsert_user_memory" in names
        # Overlapping old mock campus tools MUST NOT compete in stdio mode
        assert "hzau_query_dorm_power" not in names
        assert "hzau_query_campus_run" not in names
        assert "hzau_search_library" not in names


def _make_minimal_pdf(text: str = "") -> bytes:
    """Build a valid single-page PDF 1.4 byte payload (with or without a text layer)."""
    stream = f"BT /F1 12 Tf 72 720 Td ({text}) Tj ET".encode("latin-1") if text else b""
    objs = [
        b"1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n",
        b"2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj\n",
        b"3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >> endobj\n",
        b"4 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> endobj\n",
        f"5 0 obj << /Length {len(stream)} >> stream\n".encode("latin-1") + stream + b"\nendstream endobj\n",
    ]
    out = bytearray(b"%PDF-1.4\n")
    offsets = [0]
    for obj in objs:
        offsets.append(len(out))
        out.extend(obj)
    xref_pos = len(out)
    out.extend(f"xref\n0 {len(objs) + 1}\n0000000000 65535 f \n".encode("latin-1"))
    for off in offsets[1:]:
        out.extend(f"{off:010d} 00000 n \n".encode("latin-1"))
    out.extend(f"trailer << /Size {len(objs) + 1} /Root 1 0 R >>\nstartxref\n{xref_pos}\n%%EOF\n".encode("latin-1"))
    return bytes(out)


def test_pdf_parsing_dedup_and_blank_scan_detection():
    with TestClient(app) as client:
        headers = _fresh_user_headers(client, "2024317229903")

        # 1. Generate a real PDF with text layer
        pdf_bytes = _make_minimal_pdf("HZAU AI 2024 Curriculum: Minimum graduation credits 168, thesis 12 credits.")

        r = client.post(
            "/api/kb/upload",
            headers=headers,
            files={"file": ("ai_2024_curriculum.pdf", pdf_bytes, "application/pdf")},
        )
        assert r.status_code == 200
        assert r.json()["status"] == "READY"
        assert r.json()["chunk_count"] >= 1

        # 2. Uploading the exact same PDF again must be deduplicated by SHA-256
        r_dup = client.post(
            "/api/kb/upload",
            headers=headers,
            files={"file": ("ai_2024_curriculum.pdf", pdf_bytes, "application/pdf")},
        )
        assert r_dup.status_code == 200
        assert r_dup.json().get("duplicate") is True

        # 3. Search must retrieve real text extracted from the PDF
        r_search = client.get("/api/kb/search", headers=headers, params={"query": "168 graduation credits thesis"})
        assert r_search.status_code == 200
        assert r_search.json()["low_confidence"] is False
        assert any("168" in c["snippet"] for c in r_search.json()["citations"])

        # 4. Blank scan PDF (0 text chars) must be flagged as LIMITED
        blank_bytes = _make_minimal_pdf("")

        r_blank = client.post(
            "/api/kb/upload",
            headers=headers,
            files={"file": ("blank_scan.pdf", blank_bytes, "application/pdf")},
        )
        assert r_blank.status_code == 200
        assert r_blank.json()["status"] == "LIMITED"


def test_langgraph_stategraph_and_sse_citations_plan_preview():
    from app.agent.graph import LeoBuddyGraph

    assert hasattr(LeoBuddyGraph, "build_graph")
    with TestClient(app) as client:
        r = client.post("/api/auth/demo-login", json={"preset_role": "cs_junior_2024"})
        headers = {"Authorization": f"Bearer {r.json()['access_token']}"}

        # Policy question should emit SSE `citations` event
        r_qa = client.post(
            "/api/chat/stream",
            headers=headers,
            json={"prompt": "华农本科生缓考申请流程是什么？请查询校规知识库"},
        )
        assert r_qa.status_code == 200
        assert "event: citations" in r_qa.text

        # Schedule planning prompt should emit SSE `plan_preview` event
        deadline = (datetime.now() + timedelta(days=3)).strftime("%Y-%m-%d 22:00")
        r_plan = client.post(
            "/api/chat/stream",
            headers=headers,
            json={"prompt": f"帮我把操作系统课程设计报告（截止 {deadline}，预计4小时）排进这周课表"},
        )
        assert r_plan.status_code == 200
        assert "event: plan_preview" in r_plan.text
