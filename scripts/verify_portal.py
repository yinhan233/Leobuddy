"""华农门户与数智后勤扩展接口验证脚本。"""

from __future__ import annotations

import argparse
import ctypes
import getpass
import os
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "src"))

from leobuddy import (  # noqa: E402
    CampusPublicServices,
    CasAuthError,
    CasSession,
    PortalServicesClient,
    VenueClient,
)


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


def _supports_win_console_getpass() -> bool:
    if not sys.stdin or not sys.stdin.isatty():
        return False
    if os.name != "nt":
        return True
    try:
        kernel32 = ctypes.windll.kernel32
        handle = kernel32.GetStdHandle(-10)
        mode = ctypes.c_uint32()
        return bool(kernel32.GetConsoleMode(handle, ctypes.byref(mode)))
    except Exception:
        return False


def _read_password(plain_input: bool = False) -> str:
    if plain_input or not _supports_win_console_getpass():
        return input("请输入统一身份认证密码: ")
    print("（提示：密码输入时不显示字符，输完按回车即可）")
    return getpass.getpass("请输入统一身份认证密码: ")


def verify_public() -> bool:
    ok = True
    print("1. 测试智慧校巴线路查询 (car.hzau.edu.cn)...")
    try:
        routes = CampusPublicServices.get_bus_routes()
        names = [r.get("routeName") for r in routes]
        print(f"   -> 成功，线路数: {len(routes)}，线路: {names}")
    except Exception as exc:
        print(f"   -> 失败: {exc}")
        ok = False

    print("2. 测试智慧校巴实时位置 (car.hzau.edu.cn)...")
    try:
        online = CampusPublicServices.get_online_buses()
        total_online = sum(int(item.get("onlineCarCount") or 0) for item in online)
        print(f"   -> 成功，当前在线校巴数: {total_online}")
    except Exception as exc:
        print(f"   -> 失败: {exc}")
        ok = False

    print("3. 测试充电桩实时空闲查询 (bus.hzau.edu.cn/cdz)...")
    try:
        summary = CampusPublicServices.get_charger_status()
        print(
            f"   -> 成功，总设备: {summary['device_count']} 台，"
            f"总插孔: {summary['total_ports']} 个，当前空闲: {summary['free_ports']} 个"
        )
        bo = CampusPublicServices.get_charger_status("博园")
        print(f"   -> 博园片区设备: {bo['device_count']} 台，空闲插孔: {bo['free_ports']} 个")
    except Exception as exc:
        print(f"   -> 失败: {exc}")
        ok = False

    print("4. 测试智慧场馆签名与公开横幅接口 (zhcg.hzau.edu.cn)...")
    try:
        res = VenueClient().get_banners()
        print(f"   -> 成功，验签结果: success={res.get('success')}, code={res.get('code')}")
    except Exception as exc:
        print(f"   -> 失败: {exc}")
        ok = False

    return ok


def verify_cas_services(username: str, password: str) -> None:
    print("\n5. 测试 CAS 统一身份认证登录 (cas-paas.hzau.edu.cn)...")
    cas = CasSession()
    try:
        final_url = cas.login(username, password)
        print(f"   -> CAS 登录成功，跳转至: {final_url[:80]}")
    except CasAuthError as exc:
        print(f"   -> CAS 登录失败: {exc}")
        return

    svc = PortalServicesClient(cas)

    print("6. 测试健康云体测成绩与环湖跑 (tygl.hzau.edu.cn)...")
    try:
        ht = svc.get_health_test_scores()
        sun = svc.get_health_lake_run()
        print(f"   -> 体测总评字段: {list(ht['summary'].keys())}，体测单项条数: {len(ht['items'])}")
        if ht["items"]:
            print(f"   -> 体测单项示例: {ht['items'][:3]}")
        print(f"   -> 环湖跑表格数: {len(sun['tables'])}")
    except Exception as exc:
        print(f"   -> 失败: {exc}")

    print("7. 测试新学工请假服务目录与我的申请 (bkxgxt.hzau.edu.cn)...")
    try:
        leaves = svc.get_xgxt_services("请假")
        apps = svc.get_xgxt_my_applications()
        rows = (apps.get("data") or {}).get("rows") or []
        print(f"   -> 请假相关服务数: {len(leaves)}，名称: {[x.get('fwmc') for x in leaves]}")
        print(f"   -> 我的申请记录条数: {len(rows)}")
    except Exception as exc:
        print(f"   -> 失败: {exc}")

    print("8. 测试网络自助服务概况 (zizhu.hzau.edu.cn)...")
    try:
        net = svc.get_network_overview()
        print(f"   -> 成功 ({net['url']})，解析表格数: {len(net['tables'])}")
        if net["tables"]:
            print(f"   -> 在线会话表头: {net['tables'][0][0] if net['tables'][0] else []}")
    except Exception as exc:
        print(f"   -> 失败: {exc}")

    print("9. 测试财务办公系统首页 (cwsppt.hzau.edu.cn)...")
    try:
        fin = svc.get_finance_overview()
        print(f"   -> 成功 ({fin['url']})，页面长度: {fin['html_length']}")
    except Exception as exc:
        print(f"   -> 失败: {exc}")


def main() -> int:
    _load_dotenv(ROOT / ".env")
    parser = argparse.ArgumentParser(description="华农门户与数智后勤扩展接口验证脚本")
    parser.add_argument("--public-only", action="store_true", help="仅测试免登录公开接口")
    parser.add_argument("-u", "--username", default="", help="学号（或 .env 中 HZAU_USERNAME）")
    parser.add_argument("-p", "--password", default="", help="密码（或 .env 中 HZAU_PASSWORD）")
    parser.add_argument("--plain-input", action="store_true", help="明文输入密码")
    args = parser.parse_args()

    public_ok = verify_public()
    if args.public_only:
        return 0 if public_ok else 1

    username = args.username.strip() or os.environ.get("HZAU_USERNAME", "").strip()
    password = args.password or os.environ.get("HZAU_PASSWORD", "")
    if not username:
        username = input("\n请输入学号（直接回车跳过需要登录的接口）: ").strip()
    if not username:
        return 0 if public_ok else 1
    if not password:
        password = _read_password(plain_input=args.plain_input)

    verify_cas_services(username, password)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
