"""小型接口验证实例：检测连通性、公共接口与账号登录后的教务/校园跑接口。"""

from __future__ import annotations

import argparse
import ctypes
import datetime as dt
import getpass
import os
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "src"))

from leobuddy import ApiError, CampusClient, MfaRequiredError  # noqa: E402


def _load_dotenv(env_path: Path) -> None:
    """加载本地 .env 文件到环境变量（不覆盖已存在的环境变量）。"""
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
    """检测当前终端是否支持 Windows 原生无回显输入（避免在 IDE/Git Bash 终端卡死）。"""
    if not sys.stdin or not sys.stdin.isatty():
        return False
    if os.name != "nt":
        return True
    try:
        kernel32 = ctypes.windll.kernel32
        handle = kernel32.GetStdHandle(-10)  # STD_INPUT_HANDLE
        mode = ctypes.c_uint32()
        return bool(kernel32.GetConsoleMode(handle, ctypes.byref(mode)))
    except Exception:
        return False


def _read_password(plain_input: bool = False) -> str:
    if plain_input or not _supports_win_console_getpass():
        print("（提示：当前终端不支持隐藏回显或已启用明文输入，输入后按回车确认）")
        return input("请输入密码: ")
    print("（提示：密码输入时不会显示任何字符或星号，输完直接按回车即可）")
    return getpass.getpass("请输入密码: ")


def _default_timetable_year_term() -> tuple[int, int]:
    now = dt.date.today()
    year = now.year + 1 if now.month >= 9 else now.year
    term = 1 if (now.month >= 9 or now.month <= 2) else 2
    return year, term


def _verify_public(client: CampusClient) -> bool:
    print("1. 检测校园网连通性 (GET /port)...")
    ok, detail = client.check_connect()
    print(f"   -> 连通性: {'正常' if ok else '失败'} ({detail})")
    if not ok:
        print("   提示：当前网络可能不在校园网或校内 VPN 环境中，后续请求大概率会超时或被拦截。")

    all_ok = ok
    print("2. 测试免登录接口：获取校园指南列表 (GET /guide/list)...")
    try:
        guides = client.get_guides()
        print(f"   -> 成功，返回指南数量: {len(guides)}")
    except ApiError as exc:
        print(f"   -> 失败: {exc}")
        all_ok = False

    print("3. 测试免登录接口：查询宿舍房间列表 (GET /power/rooms: 博01栋 1楼)...")
    try:
        rooms = client.get_power_rooms("博01栋", "1楼")
        sample = rooms[0] if rooms else None
        print(f"   -> 成功，返回房间数: {len(rooms)}，示例: {sample}")
    except ApiError as exc:
        print(f"   -> 失败: {exc}")
        all_ok = False

    print("4. 测试免登录接口：查询今日空教室 (GET /freeroom: 一教1)...")
    try:
        matrix = client.get_free_rooms(site_name="一教1")
        print(f"   -> 成功，返回教室行数: {len(matrix)}")
    except ApiError as exc:
        print(f"   -> 失败: {exc}")
        all_ok = False

    print("5. 测试免登录接口：检索图书馆藏书 (GET /library/books: Python)...")
    try:
        books = client.search_books("Python", page=1)
        print(f"   -> 成功，总命中数: {books.get('totalCnt')}，本页条数: {len(books.get('bookList') or [])}")
    except ApiError as exc:
        print(f"   -> 失败: {exc}")
        all_ok = False

    return all_ok


def _ensure_login(
    client: CampusClient,
    cli_username: str = "",
    cli_password: str = "",
    plain_input: bool = False,
) -> bool:
    if client.portal_token and client.username:
        print(f"\n检测到本地已缓存会话（学号: {client.username}），将优先复用。")
        return True

    username = cli_username.strip() or os.environ.get("HZAU_USERNAME", "").strip()
    password = cli_password or os.environ.get("HZAU_PASSWORD", "")

    if not username:
        username = input("\n请输入统一身份认证学号（直接回车可跳过登录验证）: ").strip()
    if not username:
        return False
    if not password:
        password = _read_password(plain_input=plain_input)

    print("正在调用 POST /bind 进行统一身份认证登录...")
    try:
        client.login(username, password)
        print("   -> 登录成功，已缓存 portalToken。")
        return True
    except MfaRequiredError as mfa:
        print(f"   -> 需要短信二次验证（绑定手机: {mfa.phone or '未知'}）。")
        send_ans = input("是否立即发送短信验证码？[Y/n]: ").strip().lower()
        if send_ans in ("", "y", "yes"):
            client.send_sms_code(mfa.session_id)
            print("   -> 短信验证码已发送。")
        code = input("请输入收到的短信验证码: ").strip()
        client.submit_sms_code(username, mfa.session_id, code)
        print("   -> 短信验证通过，登录成功。")
        return True
    except ApiError as exc:
        print(f"   -> 登录失败: {exc}")
        return False


def _verify_authed(client: CampusClient) -> None:
    print("\n6. 测试南湖跑查询 (POST /southlake)...")
    try:
        sl = client.get_southlake()
        items = sl.get("items") or []
        print(f"   -> 成功，学院: {sl.get('college')}，学期记录条数: {len(items)}")
        if items:
            print(f"   -> 最近一条记录: {items[0]}")
    except ApiError as exc:
        print(f"   -> 失败: {exc}")

    print("7. 测试成绩查询 (POST /score: 全部学年/全部学期)...")
    try:
        scores = client.get_score("0", "0")
        print(f"   -> 成功，返回成绩条数: {len(scores)}")
        if scores:
            first = scores[0]
            print(f"   -> 示例课程: {first.get('kcmc')} | 学分: {first.get('xf')} | 成绩: {first.get('cj')} | 绩点: {first.get('jd')}")
    except ApiError as exc:
        print(f"   -> 失败: {exc}")

    print("8. 测试考试查询 (POST /exam: 全部学年/全部学期)...")
    try:
        exams = client.get_exam("0", "0")
        print(f"   -> 成功，返回考试条数: {len(exams)}")
        if exams:
            first = exams[0]
            print(f"   -> 示例考试: {first.get('kcmc')} | 时间: {first.get('kssj')} | 地点: {first.get('cdmc')}")
    except ApiError as exc:
        print(f"   -> 失败: {exc}")

    year, term = _default_timetable_year_term()
    print(f"9. 测试课表查询 (POST /timetable: year={year}, term={term})...")
    try:
        tt = client.get_timetable(year, term)
        courses = tt.get("timetableModels") or []
        print(f"   -> 成功，开学日期: {tt.get('startDate')}，课程数量: {len(courses)}")
    except ApiError as exc:
        print(f"   -> 失败: {exc}")


def main() -> int:
    _load_dotenv(ROOT / ".env")

    parser = argparse.ArgumentParser(description="「狮山有你」后端接口小型验证实例")
    parser.add_argument(
        "--public-only",
        action="store_true",
        help="仅检测校园网连通性与免登录接口，不执行账号登录验证",
    )
    parser.add_argument(
        "--reset-session",
        action="store_true",
        help="忽略并清空本地缓存会话",
    )
    parser.add_argument(
        "-u",
        "--username",
        default="",
        help="统一身份认证学号（也可配置在 .env 中的 HZAU_USERNAME）",
    )
    parser.add_argument(
        "-p",
        "--password",
        default="",
        help="统一身份认证密码（建议留空通过交互输入或写入 .env 中的 HZAU_PASSWORD）",
    )
    parser.add_argument(
        "--plain-input",
        action="store_true",
        help="使用普通可见输入方式读取密码（兼容 IDE 终端或 Git Bash）",
    )
    args = parser.parse_args()

    session_file = ROOT / ".state" / "verify.session.json"
    client = CampusClient(session_path=session_file)
    if args.reset_session:
        client.clear_session()

    public_ok = _verify_public(client)
    if args.public_only:
        return 0 if public_ok else 1

    if _ensure_login(
        client,
        cli_username=args.username,
        cli_password=args.password,
        plain_input=args.plain_input,
    ):
        _verify_authed(client)
    else:
        print("\n已跳过需要登录态的接口验证。")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
