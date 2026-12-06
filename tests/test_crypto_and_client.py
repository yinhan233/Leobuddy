"""加密算法与客户端协议行为的本地单元测试（纯内存 Mock 响应）。"""

from __future__ import annotations

import base64
import io
import json
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "src"))

from leobuddy import ApiError, CampusClient, MfaRequiredError, encrypt_password  # noqa: E402
from leobuddy.crypto import parse_rsa_public_key_pem  # noqa: E402


class _FakeHTTPResponse:
    def __init__(self, payload: dict, status: int = 200) -> None:
        self.status = status
        self._buf = io.BytesIO(json.dumps(payload, ensure_ascii=False).encode("utf-8"))

    def read(self) -> bytes:
        return self._buf.read()

    def __enter__(self) -> "_FakeHTTPResponse":
        return self

    def __exit__(self, *args) -> None:
        return None


class TestCryptoAndClient(unittest.TestCase):
    def test_rsa_key_parse_and_encrypt_format(self) -> None:
        n, e = parse_rsa_public_key_pem()
        self.assertEqual(e, 65537)
        self.assertEqual(n.bit_length(), 1024)

        cipher1 = encrypt_password("TestPass123!")
        cipher2 = encrypt_password("TestPass123!")
        self.assertTrue(cipher1.endswith("_RSA"))
        self.assertNotEqual(cipher1, cipher2)
        raw_bytes = base64.b64decode(cipher1[:-4])
        self.assertEqual(len(raw_bytes), 128)

    def test_client_flow_with_mock_transport(self) -> None:
        captured: list[tuple[str, str, dict]] = []

        def fake_urlopen(req, timeout=30.0):  # noqa: ARG001
            method = req.get_method()
            url = req.full_url
            body = json.loads(req.data.decode("utf-8")) if req.data else {}
            captured.append((method, url, body))

            if url.endswith("/guide/list"):
                return _FakeHTTPResponse({"code": 2, "msg": "成功", "data": [{"id": 1, "name": "新生指南"}]})
            if url.endswith("/bind"):
                if body.get("username") == "mfa_user":
                    return _FakeHTTPResponse({
                        "code": 22,
                        "msg": "需要短信验证",
                        "data": {"sessionId": "sid-123", "phone": "138****0000"},
                    })
                return _FakeHTTPResponse({
                    "code": 2,
                    "msg": "成功",
                    "data": {"portalToken": "pt-abc", "expireAt": 9999999999},
                })
            if url.endswith("/submitCode"):
                return _FakeHTTPResponse({
                    "code": 2,
                    "msg": "成功",
                    "data": {"portalToken": "pt-mfa", "expireAt": 9999999999},
                })
            if url.endswith("/score"):
                return _FakeHTTPResponse({
                    "code": 2,
                    "msg": "成功",
                    "token": "jwxt-new-1",
                    "data": [{"kcmc": "高等数学", "cj": "95", "xf": "4.0", "jd": "4.0"}],
                })
            if url.endswith("/southlake"):
                if body.get("portalToken") == "expired":
                    return _FakeHTTPResponse({"code": 23, "msg": "portal expired"})
                return _FakeHTTPResponse({
                    "code": 2,
                    "msg": "成功",
                    "data": {"name": "测试", "schoolId": "20230001", "items": [{"term": "2025-1", "num": "20"}]},
                })
            return _FakeHTTPResponse({"code": 5, "msg": "unsupported"})

        with patch("leobuddy.client.urlopen", side_effect=fake_urlopen):
            client = CampusClient()

            guides = client.get_guides()
            self.assertEqual(len(guides), 1)

            with self.assertRaises(MfaRequiredError) as ctx:
                client.login("mfa_user", "pwd")
            self.assertEqual(ctx.exception.session_id, "sid-123")
            client.submit_sms_code("mfa_user", "sid-123", "123456")
            self.assertEqual(client.portal_token, "pt-mfa")

            client.login("20230001", "secret")
            self.assertEqual(client.portal_token, "pt-abc")
            scores = client.get_score("2025", "1")
            self.assertEqual(scores[0]["kcmc"], "高等数学")
            self.assertEqual(client.jwxt_token, "jwxt-new-1")

            sl = client.get_southlake()
            self.assertEqual(sl["items"][0]["num"], "20")

            client.portal_token = "expired"
            with self.assertRaises(ApiError) as exp_ctx:
                client.get_southlake()
            self.assertEqual(exp_ctx.exception.code, 23)


if __name__ == "__main__":
    unittest.main()
