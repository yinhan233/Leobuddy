"""MCP (Model Context Protocol) 服务端协议与工具调用单元测试。"""

from __future__ import annotations

import io
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "src"))

from leobuddy.mcp_server import CampusMcpApp, serve_stdio  # noqa: E402


class TestMcpServer(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.app = CampusMcpApp(root_dir=Path(self._tmp.name))

    def tearDown(self) -> None:
        self._tmp.cleanup()

    def test_initialize_and_tools_list(self) -> None:
        init_resp = self.app.handle_jsonrpc({
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": {"protocolVersion": "2024-11-05"},
        })
        self.assertIsNotNone(init_resp)
        assert init_resp is not None
        self.assertEqual(init_resp["result"]["serverInfo"]["name"], "leobuddy-campus-mcp")

        # 通知消息无 id 时应返回 None
        notif = self.app.handle_jsonrpc({"jsonrpc": "2.0", "method": "notifications/initialized"})
        self.assertIsNone(notif)

        list_resp = self.app.handle_jsonrpc({"jsonrpc": "2.0", "id": 2, "method": "tools/list"})
        assert list_resp is not None
        tools = list_resp["result"]["tools"]
        names = {t["name"] for t in tools}
        self.assertGreaterEqual(len(tools), 20)
        for expected in (
            "campus_bus_routes",
            "campus_bus_realtime",
            "campus_charger_status",
            "campus_free_rooms",
            "campus_scores",
            "campus_exams",
            "campus_timetable",
            "campus_southlake_run",
            "campus_dorm_power_value",
            "campus_health_test_scores",
            "campus_leave_services",
            "campus_leave_applications",
            "campus_network_overview",
            "campus_payment_entries",
            "campus_venue_banners",
        ):
            self.assertIn(expected, names)

    def test_call_public_tools_and_payment_entries(self) -> None:
        fake_charger = {"device_count": 2, "total_ports": 20, "free_ports": 5, "devices": []}
        with patch("leobuddy.mcp_server.CampusPublicServices.get_charger_status", return_value=fake_charger):
            resp = self.app.handle_jsonrpc({
                "jsonrpc": "2.0",
                "id": 3,
                "method": "tools/call",
                "params": {"name": "campus_charger_status", "arguments": {"group_keyword": "博园"}},
            })
        assert resp is not None
        self.assertFalse(resp["result"]["isError"])
        payload = json.loads(resp["result"]["content"][0]["text"])
        self.assertEqual(payload["free_ports"], 5)

        pay_resp = self.app.handle_jsonrpc({
            "jsonrpc": "2.0",
            "id": 4,
            "method": "tools/call",
            "params": {"name": "campus_payment_entries", "arguments": {"fee_type": "tuition"}},
        })
        assert pay_resp is not None
        self.assertFalse(pay_resp["result"]["isError"])
        pay_data = json.loads(pay_resp["result"]["content"][0]["text"])
        self.assertEqual(pay_data["entries"][0]["fee_type"], "tuition")

    def test_auto_login_and_power_room_lookup(self) -> None:
        with patch.dict(os.environ, {"HZAU_USERNAME": "20240001", "HZAU_PASSWORD": "secret"}):
            with (
                patch.object(self.app.app_client, "login", return_value={"portalToken": "tok", "expireAt": 123}) as m_login,
                patch.object(self.app.app_client, "get_power_rooms", return_value=[{"value": "26401", "text": "博1-101"}]),
                patch.object(self.app.app_client, "get_power_value", return_value={"code": "26401", "value": 42.5}),
            ):
                def _set_tok(u: str, p: str) -> dict:
                    self.app.app_client.username = u
                    self.app.app_client.portal_token = "tok"
                    return {"portalToken": "tok", "expireAt": 123}

                m_login.side_effect = _set_tok
                resp = self.app.handle_jsonrpc({
                    "jsonrpc": "2.0",
                    "id": 5,
                    "method": "tools/call",
                    "params": {
                        "name": "campus_dorm_power_value",
                        "arguments": {"build_name": "博01栋", "floor_name": "1楼", "room_name": "101"},
                    },
                })
        assert resp is not None
        self.assertFalse(resp["result"]["isError"])
        data = json.loads(resp["result"]["content"][0]["text"])
        self.assertEqual(data["value"], 42.5)

    def test_error_handling_and_stdio_loop(self) -> None:
        stdin = io.StringIO(
            json.dumps({"jsonrpc": "2.0", "id": 10, "method": "ping"}) + "\n"
            + json.dumps({"jsonrpc": "2.0", "id": 11, "method": "tools/call", "params": {"name": "no_such_tool"}}) + "\n"
        )
        stdout = io.StringIO()
        code = serve_stdio(self.app, stdin=stdin, stdout=stdout)
        self.assertEqual(code, 0)
        lines = [json.loads(line) for line in stdout.getvalue().splitlines() if line.strip()]
        self.assertEqual(len(lines), 2)
        self.assertEqual(lines[0]["result"], {})
        self.assertEqual(lines[1]["error"]["code"], -32602)


if __name__ == "__main__":
    unittest.main()
