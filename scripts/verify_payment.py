"""学费、网费、电费缴费入口与支付跳转验证脚本。

本脚本只检查公开入口状态、打印官方缴费/支付链接，不会发起支付或扣款。
"""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import sys
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "src"))

from leobuddy import CampusPaymentService, CasAuthError, CasSession  # noqa: E402

UA = {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64)"}


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):  # noqa: D401
        return None


def _probe(url: str) -> tuple[int | None, str]:
    """请求 URL 但不跟随跳转，返回 (状态码, Location)。"""
    opener = urllib.request.build_opener(_NoRedirect)
    req = urllib.request.Request(url, headers=UA)
    try:
        with opener.open(req, timeout=15) as resp:
            return resp.status, ""
    except urllib.error.HTTPError as exc:
        return exc.code, exc.headers.get("Location", "")
    except Exception as exc:  # noqa: BLE001
        print(f"   -> 网络错误: {type(exc).__name__}: {exc}")
        return None, ""


def _load_dotenv(env_path: Path) -> None:
    if not env_path.exists():
        return
    for raw_line in env_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip().strip('"').strip("'")
        if key and key not in os.environ:
            os.environ[key] = value


def verify_public() -> bool:
    checks = [
        ("网费充值页", f"{CampusPaymentService.ZIZHU_BASE}/pays", {302}, "/login"),
        (
            "网费支付宝跳转",
            f"{CampusPaymentService.ZIZHU_BASE}/pay/alipay",
            {302},
            "/login",
        ),
        (
            "网费微信网页直链",
            f"{CampusPaymentService.ZIZHU_BASE}/pay/wechat",
            {404},
            "",
        ),
        ("电费移动端", CampusPaymentService.SDGL_MOBILE, {200}, ""),
        ("学费统一支付平台", CampusPaymentService.JCCPAY_BASE, {200}, ""),
    ]
    ok = True
    for index, (name, url, expected_status, expected_location) in enumerate(checks, 1):
        status, location = _probe(url)
        passed = status in expected_status and expected_location in location
        if not passed:
            ok = False
        print(f"{index}. {name}: {url}")
        print(
            f"   -> status={status}, location={location[:120] or '-'}, "
            f"{'符合预期' if passed else '与预期不符'}"
        )
    return ok


def verify_login(username: str, password: str) -> bool:
    print("\n6. CAS 登录后解析网费充值渠道（只读取 /pays，不访问支付链接）...")
    cas = CasSession()
    try:
        final_url = cas.login(username, password)
        print(f"   -> CAS 登录成功: {final_url[:100]}")
        result = CampusPaymentService.resolve_network_payment_links(cas)
        print(f"   -> 充值页响应: status={result['status']}, url={result['url']}")
        print(f"   -> 支付宝链接: {result['alipay'] or '未解析到'}")
        print(f"   -> 微信链接: {result['wechat'] or '未解析到（网费微信渠道需企业微信工作台）'}")
        print("   -> 已停在跳转响应，未进入收银台、未发起支付")
        return bool(result["alipay"])
    except CasAuthError as exc:
        print(f"   -> 登录/解析失败: {exc}")
        return False


def main() -> int:
    parser = argparse.ArgumentParser(description="华农学费/网费/电费缴费入口验证")
    parser.add_argument("--login", action="store_true", help="使用 .env 账号登录并解析网费支付链接")
    args = parser.parse_args()

    print("缴费入口（只返回官方链接，不发起支付）:")
    print(
        json.dumps(
            [entry.to_dict() for entry in CampusPaymentService.list_entries()],
            ensure_ascii=False,
            indent=2,
        )
    )

    print("\n公开入口跳转检查:")
    public_ok = verify_public()

    login_ok = True
    if args.login:
        _load_dotenv(ROOT / ".env")
        username = os.environ.get("HZAU_USERNAME", "").strip()
        password = os.environ.get("HZAU_PASSWORD", "")
        if not username or not password:
            print("\n未在 .env 中找到 HZAU_USERNAME / HZAU_PASSWORD，跳过登录验证")
            login_ok = False
        else:
            login_ok = verify_login(username, password)

    return 0 if public_ok and login_ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
