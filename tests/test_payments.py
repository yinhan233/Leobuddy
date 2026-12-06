"""缴费入口、支付渠道链接整理与网络自助充值页解析单元测试。"""

from __future__ import annotations

from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "src"))

from leobuddy import CampusPaymentService, extract_payment_links  # noqa: E402


class TestPaymentLinks(unittest.TestCase):
    def test_entries_cover_tuition_network_and_electricity(self) -> None:
        entries = {entry.fee_type: entry for entry in CampusPaymentService.list_entries()}
        self.assertEqual(set(entries), {"tuition", "network", "electricity"})
        self.assertEqual(
            entries["network"].entry_url, "https://zizhu.hzau.edu.cn/pays"
        )
        self.assertTrue(entries["network"].requires_login)
        self.assertIn("alipay", [channel.key for channel in entries["network"].channels])
        self.assertEqual(entries["electricity"].channels[0].key, "wecom")
        self.assertEqual(len(entries["tuition"].channels), 2)

    def test_wecom_oauth_url(self) -> None:
        url = CampusPaymentService.build_wecom_oauth_url()
        self.assertIn("open.weixin.qq.com/connect/oauth2/authorize", url)
        self.assertIn("appid=wxc0d5e05946cff6e1", url)
        self.assertIn("agentid=1000143", url)
        self.assertIn("scope=snsapi_base", url)
        self.assertIn("state=qywx", url)

    def test_extract_payment_links(self) -> None:
        html = """
        <html><body>
          <a href="/pay/alipay">支付宝充值</a>
          <a href="/pays">充值套餐</a>
          <a href="https://example.com/wechat/pay?order=1">微信支付</a>
        </body></html>
        """
        links = extract_payment_links(html, "https://zizhu.hzau.edu.cn/pays")
        self.assertIn("https://zizhu.hzau.edu.cn/pay/alipay", links)
        self.assertIn("https://example.com/wechat/pay?order=1", links)
        self.assertTrue(all(link.startswith("http") for link in links))

    def test_resolve_network_links_reads_pays_redirect_only(self) -> None:
        class FakeCas:
            logged_in = True

            def __init__(self) -> None:
                self.calls: list[str] = []

            def get_text(self, url: str, params=None, **kwargs):
                self.calls.append(url)
                return "https://zizhu.hzau.edu.cn/home", "<html></html>"

            def request(self, method: str, url: str, **kwargs):
                self.calls.append(url)
                return 302, "https://zizhu.hzau.edu.cn/pay/alipay", ""

        cas = FakeCas()
        result = CampusPaymentService.resolve_network_payment_links(cas)
        self.assertEqual(result["status"], 302)
        self.assertFalse(result["followed"])
        self.assertEqual(result["alipay"], ["https://zizhu.hzau.edu.cn/pay/alipay"])
        self.assertEqual(result["wechat"], [])
        self.assertFalse(any("/pay/alipay" in url for url in cas.calls))


if __name__ == "__main__":
    unittest.main()
