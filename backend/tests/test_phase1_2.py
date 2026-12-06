from __future__ import annotations

import os

from fastapi.testclient import TestClient

os.environ.setdefault("DATABASE_URL", "sqlite:///./data/test_leobuddy.db")

from app.db.database import SessionLocal  # noqa: E402
from app.db.models import UserLLMConfig  # noqa: E402
from app.main import app  # noqa: E402


def test_phase1_byok_encryption_and_phase2_extensions():
    with TestClient(app) as client:
        r = client.post("/api/auth/demo-login", json={"preset_role": "cs_junior_2024"})
        assert r.status_code == 200
        headers = {"Authorization": f"Bearer {r.json()['access_token']}"}
        user_id = r.json()["user"]["user_id"]

        # 1. BYOK save, mask & verify DB encryption (never plaintext)
        fake_key = "sk-test-1234567890abcdef"
        r = client.put(
            "/api/settings/llm",
            headers=headers,
            json={
                "provider_name": "deepseek",
                "base_url": "https://api.deepseek.com/v1",
                "model_name": "deepseek-chat",
                "api_key": fake_key,
                "is_active": True,
            },
        )
        assert r.status_code == 200
        assert r.json()["saved"] is True
        assert fake_key not in r.json()["api_key_masked"]
        assert r.json()["api_key_masked"].endswith("cdef")

        db = SessionLocal()
        try:
            row = db.query(UserLLMConfig).filter(UserLLMConfig.user_id == user_id).first()
            assert row is not None
            assert fake_key not in row.api_key_encrypted
        finally:
            db.close()

        r = client.get("/api/settings/llm", headers=headers)
        assert r.status_code == 200
        assert r.json()["configured_by_user"] is True
        assert r.json()["effective_source"] == "user_byok"

        # Delete BYOK so system default (.env DeepSeek) is restored
        r = client.delete("/api/settings/llm", headers=headers)
        assert r.status_code == 200
        assert r.json()["deleted"] is True

        # 2. ToolRegistry schemas (deduplicated real MCP + personal tools)
        r = client.get("/api/tools/schemas")
        assert r.status_code == 200
        names = [t["function"]["name"] for t in r.json()["tools"]]
        assert len(names) >= 11
        assert "campus_dorm_power_value" in names or "hzau_query_dorm_power" in names
        assert "campus_library_search" in names or "hzau_search_library" in names

        # 3. Dorm power subscription binding (explicit allow_mock=true for offline fallback assertion)
        r = client.put(
            "/api/hzau/subscriptions/dorm_power",
            headers=headers,
            json={"building": "博园3栋", "floor": "4层", "room": "408"},
        )
        assert r.status_code == 200

        r = client.get("/api/hzau/dorm-power", headers=headers, params={"allow_mock": "true"})
        assert r.status_code == 200
        assert r.json()["building"] == "博园3栋"
        assert r.json()["room"] == "408"

        # 4. Library search (real HZAU library or mock fallback)
        r = client.get("/api/hzau/library/search", params={"keyword": "深度学习"})
        assert r.status_code == 200
        body = r.json()
        assert body["source"] in ("HZAU_REAL_LIBRARY", "MOCK_HZAU_LIBRARY")
