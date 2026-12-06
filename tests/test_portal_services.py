"""门户扩展服务、CAS 加密、智慧场馆签名与 HTML 表格解析单元测试。"""

from __future__ import annotations

import base64
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "src"))

from leobuddy import (  # noqa: E402
    PUBLIC_KEY_PEM,
    CampusPublicServices,
    CasSession,
    PortalServicesClient,
    VenueClient,
    encrypt_cas_password,
    parse_html_tables,
)


class TestPortalServices(unittest.TestCase):
    def test_cas_rsa_prefix_and_length(self) -> None:
        encoded = encrypt_cas_password("SamplePass!123", PUBLIC_KEY_PEM)
        self.assertTrue(encoded.startswith("__RSA__"))
        raw = base64.b64decode(encoded[len("__RSA__"):])
        self.assertEqual(len(raw), 128)

    def test_venue_sign_generation(self) -> None:
        key = VenueClient.derive_sign_key()
        self.assertEqual(len(key), 32)
        params = VenueClient.build_sign_params()
        self.assertEqual(params["appId"], VenueClient.APP_ID)
        self.assertEqual(len(params["nonce"]), 32)
        self.assertEqual(len(params["sign"]), 32)

    def test_parse_html_tables_for_health_cloud(self) -> None:
        html = """
        <html><body>
        <table>
          <tr><th>学年</th><th>总分</th><th>等级</th></tr>
          <tr><td>2024-2025</td><td>86.5</td><td>良好</td></tr>
        </table>
        </body></html>
        """
        tables = parse_html_tables(html)
        self.assertEqual(len(tables), 1)
        self.assertEqual(tables[0][0], ["学年", "总分", "等级"])
        self.assertEqual(tables[0][1], ["2024-2025", "86.5", "良好"])

    def test_charger_filter_aggregation(self) -> None:
        fake_status = {
            "server_time": 1700000000,
            "devices": [
                {"id": "1", "name": "博园8栋右侧", "group": "博园8栋", "count": 10, "free": 3},
                {"id": "2", "name": "荟园1栋", "group": "荟园1栋", "count": 10, "free": 0},
            ],
        }
        with patch("leobuddy.portal_services._public_json", return_value=fake_status):
            bo = CampusPublicServices.get_charger_status("博园")
            self.assertEqual(bo["device_count"], 1)
            self.assertEqual(bo["total_ports"], 10)
            self.assertEqual(bo["free_ports"], 3)

    def test_portal_client_uses_cas_session(self) -> None:
        cas = CasSession()
        cas.logged_in = True
        client = PortalServicesClient(cas)
        html = """
        <table><tr><td>测试年度</td><td>2026</td><td>成绩</td><td>85.0</td></tr></table>
        <table>
          <tr><th>项目</th><th>成绩</th><th>得分</th><th>等级</th><th>项目</th><th>成绩</th><th>得分</th><th>等级</th></tr>
          <tr><td>身体形态(BMI)</td><td>21.5</td><td>100</td><td>正常</td><td>立定跳远</td><td>240厘米</td><td>80</td><td>良好</td></tr>
        </table>
        """
        with patch.object(cas, "get_text", return_value=("https://tygl.hzau.edu.cn/main.php", html)):
            res = client.get_health_test_scores("2025-2026_1")
            self.assertEqual(res["summary"]["成绩"], "85.0")
            self.assertEqual(len(res["items"]), 2)
            self.assertEqual(res["items"][0]["item"], "身体形态(BMI)")
            self.assertEqual(res["items"][1]["score"], "80")


if __name__ == "__main__":
    unittest.main()
