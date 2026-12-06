"""华中农业大学校园服务 MCP (Model Context Protocol) 标准 stdio 服务端。"""

from __future__ import annotations

from dataclasses import dataclass
import datetime as dt
import json
import os
from pathlib import Path
import sys
from typing import Any, Callable

from .cas import CasAuthError, CasSession
from .client import ApiError, CampusClient, MfaRequiredError
from .payments import CampusPaymentService
from .portal_services import CampusPublicServices, PortalServicesClient, VenueClient

PROTOCOL_VERSION = "2024-11-05"
SERVER_NAME = "leobuddy-campus-mcp"
SERVER_VERSION = "0.1.0"


def load_dotenv(env_path: Path) -> None:
    """加载项目根目录 .env 到环境变量（不覆盖已存在的环境变量）。"""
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


@dataclass(frozen=True)
class ToolSpec:
    """单个 MCP 工具的元信息与执行回调。"""

    name: str
    description: str
    input_schema: dict[str, Any]
    handler: Callable[[dict[str, Any]], Any]

    def to_mcp_dict(self) -> dict[str, Any]:
        return {
            "name": self.name,
            "description": self.description,
            "inputSchema": self.input_schema,
        }


class CampusMcpApp:
    """聚合校园客户端与 CAS 会话的 MCP 工具调度核心。"""

    def __init__(self, root_dir: Path | None = None) -> None:
        self.root_dir = root_dir or Path(__file__).resolve().parent.parent.parent
        load_dotenv(self.root_dir / ".env")
        self.app_client = CampusClient(
            session_path=self.root_dir / ".state" / "mcp.session.json"
        )
        self.cas_session = CasSession()
        self.portal_client = PortalServicesClient(self.cas_session)
        self.tools: dict[str, ToolSpec] = {}
        self._register_tools()

    def _env_credentials(self) -> tuple[str, str]:
        return os.environ.get("HZAU_USERNAME", "").strip(), os.environ.get("HZAU_PASSWORD", "")

    def _ensure_app_login(self) -> None:
        if self.app_client.portal_token and self.app_client.username:
            return
        username, password = self._env_credentials()
        if not username or not password:
            raise ApiError("尚未登录「狮山有你」后端，请先调用 campus_login_app 或配置 .env")
        self.app_client.login(username, password)

    def _call_app_with_auto_refresh(self, fn: Callable[[], Any]) -> Any:
        self._ensure_app_login()
        try:
            return fn()
        except ApiError as exc:
            if exc.code == 23:
                username, password = self._env_credentials()
                if username and password:
                    self.app_client.login(username, password)
                    return fn()
            raise

    def _ensure_cas_login(self, username: str = "", password: str = "") -> None:
        if self.cas_session.logged_in and not username:
            return
        u = username.strip() or os.environ.get("HZAU_USERNAME", "").strip()
        p = password or os.environ.get("HZAU_PASSWORD", "")
        if not u or not p:
            raise CasAuthError("尚未完成 CAS 登录，请先在 .env 配置 HZAU_USERNAME / HZAU_PASSWORD")
        self.cas_session.login(u, p)

    def _register(self, spec: ToolSpec) -> None:
        self.tools[spec.name] = spec

    def _register_tools(self) -> None:
        # ---- 免登录公共工具 ----
        self._register(ToolSpec(
            name="campus_bus_routes",
            description="查询华中农业大学智慧校巴全部线路与沿途站点列表（免登录）。",
            input_schema={"type": "object", "properties": {}, "additionalProperties": False},
            handler=lambda args: {"routes": CampusPublicServices.get_bus_routes()},
        ))
        self._register(ToolSpec(
            name="campus_bus_realtime",
            description="查询当前在线运行的华农校巴实时经纬度、车牌号与车速（免登录）。",
            input_schema={"type": "object", "properties": {}, "additionalProperties": False},
            handler=lambda args: {"online_vehicles": CampusPublicServices.get_online_buses()},
        ))
        self._register(ToolSpec(
            name="campus_charger_status",
            description="查询华农校园充电桩实时空闲状态，支持按区域或楼栋关键字（如 博园、荟园、南苑）筛选（免登录）。",
            input_schema={
                "type": "object",
                "properties": {
                    "group_keyword": {
                        "type": "string",
                        "description": "可选，区域或楼栋名称关键字，如 '博园' 或 '荟园8栋'",
                        "default": "",
                    }
                },
                "additionalProperties": False,
            },
            handler=lambda args: CampusPublicServices.get_charger_status(args.get("group_keyword", "")),
        ))
        self._register(ToolSpec(
            name="campus_charger_places",
            description="获取校园充电桩所在楼栋的经纬度点位字典（免登录）。",
            input_schema={"type": "object", "properties": {}, "additionalProperties": False},
            handler=lambda args: {"places": CampusPublicServices.get_charger_places()},
        ))
        self._register(ToolSpec(
            name="campus_free_rooms",
            description="查询指定日期和教学楼楼层的空教室状态矩阵（免登录）。矩阵每行代表教室(楼层*100+序号)，每列对应 1~2/3~4/5~6/7~8/9~11 节。",
            input_schema={
                "type": "object",
                "properties": {
                    "date_str": {
                        "type": "string",
                        "description": "查询日期，格式 YYYY-MM-DD，默认当天",
                    },
                    "site_name": {
                        "type": "string",
                        "description": "教学楼与楼层标识，如 '一教1'、'二教3'、'三教A2'、'四教B1'",
                        "default": "一教1",
                    },
                },
                "additionalProperties": False,
            },
            handler=lambda args: {
                "date_str": args.get("date_str") or dt.date.today().strftime("%Y-%m-%d"),
                "site_name": args.get("site_name", "一教1"),
                "periods": ["1~2节", "3~4节", "5~6节", "7~8节", "9~11节"],
                "matrix": self.app_client.get_free_rooms(
                    date_str=args.get("date_str"),
                    site_name=args.get("site_name", "一教1"),
                ),
            },
        ))
        self._register(ToolSpec(
            name="campus_dorm_power_rooms",
            description="查询宿舍楼栋与楼层对应的寝室房间代码列表，可用于后续查询电费（免登录）。",
            input_schema={
                "type": "object",
                "properties": {
                    "build_name": {
                        "type": "string",
                        "description": "楼栋名称，如 '博01栋'、'博12栋A'、'荟13栋'",
                    },
                    "floor_name": {
                        "type": "string",
                        "description": "楼层名称，如 '1楼' 到 '6楼'",
                    },
                },
                "required": ["build_name", "floor_name"],
                "additionalProperties": False,
            },
            handler=lambda args: {
                "build_name": args["build_name"],
                "floor_name": args["floor_name"],
                "rooms": self.app_client.get_power_rooms(args["build_name"], args["floor_name"]),
            },
        ))
        self._register(ToolSpec(
            name="campus_library_search",
            description="检索华农图书馆藏书列表（免登录）。",
            input_schema={
                "type": "object",
                "properties": {
                    "keyword": {"type": "string", "description": "搜索关键词"},
                    "search_type": {
                        "type": "string",
                        "enum": ["wrd", "wti", "wau"],
                        "description": "检索字段：wrd(全部关键词), wti(书名), wau(作者)",
                        "default": "wrd",
                    },
                    "page": {"type": "integer", "minimum": 1, "default": 1},
                },
                "required": ["keyword"],
                "additionalProperties": False,
            },
            handler=lambda args: self.app_client.search_books(
                keyword=args["keyword"],
                search_type=args.get("search_type", "wrd"),
                page=int(args.get("page", 1)),
            ),
        ))
        self._register(ToolSpec(
            name="campus_guides",
            description="获取校园生活指南列表（免登录）。",
            input_schema={"type": "object", "properties": {}, "additionalProperties": False},
            handler=lambda args: {"guides": self.app_client.get_guides()},
        ))

        # ---- 狮山有你认证管理 ----
        self._register(ToolSpec(
            name="campus_login_app",
            description="登录「狮山有你」后端服务并缓存会话令牌（不返回敏感令牌原文）；若账号开启短信二次验证会返回 mfa_required。",
            input_schema={
                "type": "object",
                "properties": {
                    "username": {"type": "string", "description": "学号（留空则尝试读取 .env）"},
                    "password": {"type": "string", "description": "密码（留空则尝试读取 .env）"},
                },
                "additionalProperties": False,
            },
            handler=self._handle_login_app,
        ))
        self._register(ToolSpec(
            name="campus_send_sms_code",
            description="在「狮山有你」登录触发短信验证(MFA)时发送短信验证码。",
            input_schema={
                "type": "object",
                "properties": {
                    "session_id": {"type": "string", "description": "登录返回的 MFA session_id"},
                },
                "required": ["session_id"],
                "additionalProperties": False,
            },
            handler=lambda args: {
                "sent": True,
                "msg": self.app_client.send_sms_code(args["session_id"]).msg or "验证码已发送",
            },
        ))
        self._register(ToolSpec(
            name="campus_submit_sms_code",
            description="提交短信验证码完成「狮山有你」登录。",
            input_schema={
                "type": "object",
                "properties": {
                    "username": {"type": "string", "description": "学号"},
                    "session_id": {"type": "string", "description": "MFA session_id"},
                    "sms_code": {"type": "string", "description": "短信验证码"},
                },
                "required": ["username", "session_id", "sms_code"],
                "additionalProperties": False,
            },
            handler=self._handle_submit_sms,
        ))

        # ---- 教务与生活（狮山有你登录态） ----
        self._register(ToolSpec(
            name="campus_scores",
            description="查询课程成绩、学分与绩点，支持按学年与学期筛选（需在校园网/VPN 并具备登录态，支持 .env 自动登录）。",
            input_schema={
                "type": "object",
                "properties": {
                    "xnm": {
                        "type": "string",
                        "description": "学年起始年（如 '2025' 表示 2025-2026 学年），'0' 表示全部学年",
                        "default": "0",
                    },
                    "xqm": {
                        "type": "string",
                        "enum": ["0", "1", "2"],
                        "description": "学期：'0' 全部学期，'1' 第1学期，'2' 第2学期",
                        "default": "0",
                    },
                },
                "additionalProperties": False,
            },
            handler=lambda args: {
                "xnm": args.get("xnm", "0"),
                "xqm": args.get("xqm", "0"),
                "scores": self._call_app_with_auto_refresh(
                    lambda: self.app_client.get_score(args.get("xnm", "0"), args.get("xqm", "0"))
                ),
            },
        ))
        self._register(ToolSpec(
            name="campus_exams",
            description="查询考试时间、考场地点与座位号（支持 .env 自动登录）。",
            input_schema={
                "type": "object",
                "properties": {
                    "xnm": {"type": "string", "description": "学年起始年或 '0'(全部)", "default": "0"},
                    "xqm": {"type": "string", "enum": ["0", "1", "2"], "default": "0"},
                },
                "additionalProperties": False,
            },
            handler=lambda args: {
                "xnm": args.get("xnm", "0"),
                "xqm": args.get("xqm", "0"),
                "exams": self._call_app_with_auto_refresh(
                    lambda: self.app_client.get_exam(args.get("xnm", "0"), args.get("xqm", "0"))
                ),
            },
        ))
        self._register(ToolSpec(
            name="campus_timetable",
            description="查询指定学年和学期的课程表（支持 .env 自动登录）。例如 2025-2026 学年对应 year=2026。",
            input_schema={
                "type": "object",
                "properties": {
                    "year": {"type": "integer", "description": "学年结束年份（默认按当前时间自动推算）"},
                    "term": {"type": "integer", "enum": [1, 2], "description": "学期 1 或 2"},
                },
                "additionalProperties": False,
            },
            handler=self._handle_timetable,
        ))
        self._register(ToolSpec(
            name="campus_southlake_run",
            description="查询南湖跑（校园跑）分学期统计与有效次数（支持 .env 自动登录）。",
            input_schema={"type": "object", "properties": {}, "additionalProperties": False},
            handler=lambda args: self._call_app_with_auto_refresh(self.app_client.get_southlake),
        ))
        self._register(ToolSpec(
            name="campus_dorm_power_value",
            description="查询宿舍剩余电量，可直接传 room_code，或传入 build_name + floor_name + room_name 自动匹配房间代码。",
            input_schema={
                "type": "object",
                "properties": {
                    "room_code": {"type": "string", "description": "房间代码（如 '26401'）"},
                    "build_name": {"type": "string", "description": "楼栋名称（如 '博01栋'、'荟13栋'）"},
                    "floor_name": {"type": "string", "description": "楼层（如 '1楼'）"},
                    "room_name": {"type": "string", "description": "房间号或房间名称关键字（如 '101' 或 '博1-101'）"},
                },
                "additionalProperties": False,
            },
            handler=self._handle_dorm_power_value,
        ))

        # ---- 门户与数智后勤（CAS 登录态，支持 .env 自动登录） ----
        self._register(ToolSpec(
            name="campus_health_test_scores",
            description="查询健康云体质测试成绩总评与各体测单项分数、等级（BMI、肺活量、50米、立定跳远等）。",
            input_schema={
                "type": "object",
                "properties": {
                    "year": {
                        "type": "string",
                        "description": "可选学年参数，例如 '2025-2026_1'，留空查询默认年度",
                        "default": "",
                    }
                },
                "additionalProperties": False,
            },
            handler=lambda args: self._with_cas(
                lambda: self.portal_client.get_health_test_scores(args.get("year", ""))
            ),
        ))
        self._register(ToolSpec(
            name="campus_health_pe_scores",
            description="查询健康云体育课程成绩。",
            input_schema={"type": "object", "properties": {}, "additionalProperties": False},
            handler=lambda args: self._with_cas(self.portal_client.get_health_pe_scores),
        ))
        self._register(ToolSpec(
            name="campus_health_lake_run",
            description="查询健康云课外锻炼（环湖跑）统计与记录表格。",
            input_schema={"type": "object", "properties": {}, "additionalProperties": False},
            handler=lambda args: self._with_cas(self.portal_client.get_health_lake_run),
        ))
        self._register(ToolSpec(
            name="campus_health_test_orders",
            description="查询健康云体测预约状态。",
            input_schema={"type": "object", "properties": {}, "additionalProperties": False},
            handler=lambda args: self._with_cas(self.portal_client.get_health_test_orders),
        ))
        self._register(ToolSpec(
            name="campus_leave_services",
            description="查询新学工系统服务目录（默认过滤含'请假'的服务及开放时间，也可传空查看全部 55 项学工服务）。",
            input_schema={
                "type": "object",
                "properties": {
                    "keyword": {
                        "type": "string",
                        "description": "过滤关键字，默认 '请假'；传空字符串返回全部服务",
                        "default": "请假",
                    }
                },
                "additionalProperties": False,
            },
            handler=lambda args: {
                "services": self._with_cas(
                    lambda: self.portal_client.get_xgxt_services(args.get("keyword", "请假"))
                )
            },
        ))
        self._register(ToolSpec(
            name="campus_leave_applications",
            description="查询新学工系统个人请假及事务申请审批记录。",
            input_schema={
                "type": "object",
                "properties": {
                    "flow_status": {
                        "type": "string",
                        "description": "流程状态，默认 'underway,back,wait'",
                        "default": "underway,back,wait",
                    },
                    "page": {"type": "integer", "minimum": 1, "default": 1},
                    "show_count": {"type": "integer", "minimum": 1, "maximum": 50, "default": 10},
                },
                "additionalProperties": False,
            },
            handler=lambda args: self._with_cas(
                lambda: self.portal_client.get_xgxt_my_applications(
                    flow_status=args.get("flow_status", "underway,back,wait"),
                    page=int(args.get("page", 1)),
                    show_count=int(args.get("show_count", 10)),
                )
            ),
        ))
        self._register(ToolSpec(
            name="campus_network_overview",
            description="查询校园网账户概况、套餐名称、已用流量与当前在线设备（基于网络自助服务）。",
            input_schema={"type": "object", "properties": {}, "additionalProperties": False},
            handler=lambda args: self._with_cas(self.portal_client.get_network_overview),
        ))
        self._register(ToolSpec(
            name="campus_finance_overview",
            description="查询财务办公系统基本信息与缴费子系统入口概况。",
            input_schema={"type": "object", "properties": {}, "additionalProperties": False},
            handler=lambda args: self._with_cas(self.portal_client.get_finance_overview),
        ))
        self._register(ToolSpec(
            name="campus_payment_entries",
            description="获取学费、网费、电费的官方缴费入口与支付渠道链接（只返回官方入口/跳转链接，不自动生成订单或扣款）。",
            input_schema={
                "type": "object",
                "properties": {
                    "fee_type": {
                        "type": "string",
                        "enum": ["all", "tuition", "network", "electricity"],
                        "description": "费用类型：all/tuition/network/electricity",
                        "default": "all",
                    },
                    "resolve_network_links": {
                        "type": "boolean",
                        "description": "是否使用 CAS 实时解析网费充值页的支付宝/微信跳转链接",
                        "default": False,
                    },
                },
                "additionalProperties": False,
            },
            handler=self._handle_payment_entries,
        ))
        self._register(ToolSpec(
            name="campus_venue_banners",
            description="获取智慧场馆公开横幅信息（自动附带前端 MD5 接口签名，免登录）。",
            input_schema={"type": "object", "properties": {}, "additionalProperties": False},
            handler=lambda args: VenueClient().get_banners(),
        ))
        self._register(ToolSpec(
            name="campus_venue_query",
            description="查询智慧场馆运动场地只读信息（需传入登录后获取的场馆 token）。",
            input_schema={
                "type": "object",
                "properties": {
                    "token": {"type": "string", "description": "智慧场馆登录态 token"},
                    "action": {
                        "type": "string",
                        "enum": ["site_types", "scenes", "current_page", "reserve_records"],
                        "description": "查询动作类型",
                        "default": "scenes",
                    },
                    "payload": {
                        "type": "object",
                        "description": "可选 POST 查询参数（用于 current_page 或 reserve_records）",
                    },
                },
                "required": ["token"],
                "additionalProperties": False,
            },
            handler=self._handle_venue_query,
        ))

    def _with_cas(self, fn: Callable[[], Any]) -> Any:
        self._ensure_cas_login()
        return fn()

    def _handle_login_app(self, args: dict[str, Any]) -> dict[str, Any]:
        env_u, env_p = self._env_credentials()
        username = (args.get("username") or env_u).strip()
        password = args.get("password") or env_p
        if not username or not password:
            raise ApiError("请提供学号和密码，或在本地 .env 配置 HZAU_USERNAME / HZAU_PASSWORD")
        try:
            data = self.app_client.login(username, password)
            return {
                "status": "ok",
                "username": username,
                "expire_at": data.get("expireAt"),
            }
        except MfaRequiredError as mfa:
            return {
                "status": "mfa_required",
                "username": username,
                "session_id": mfa.session_id,
                "phone": mfa.phone,
                "message": "需要短信二次验证，请先调用 campus_send_sms_code 再调用 campus_submit_sms_code",
            }

    def _handle_submit_sms(self, args: dict[str, Any]) -> dict[str, Any]:
        data = self.app_client.submit_sms_code(
            username=args["username"],
            session_id=args["session_id"],
            sms_code=args["sms_code"],
        )
        return {
            "status": "ok",
            "username": args["username"],
            "expire_at": data.get("expireAt"),
        }

    def _handle_timetable(self, args: dict[str, Any]) -> dict[str, Any]:
        now = dt.date.today()
        default_year = now.year + 1 if now.month >= 9 else now.year
        default_term = 1 if (now.month >= 9 or now.month <= 2) else 2
        year = int(args.get("year") or default_year)
        term = int(args.get("term") or default_term)
        return {
            "year": year,
            "term": term,
            "timetable": self._call_app_with_auto_refresh(
                lambda: self.app_client.get_timetable(year, term)
            ),
        }

    def _handle_dorm_power_value(self, args: dict[str, Any]) -> dict[str, Any]:
        room_code = (args.get("room_code") or "").strip()
        if not room_code:
            build_name = (args.get("build_name") or "").strip()
            floor_name = (args.get("floor_name") or "").strip()
            room_name = (args.get("room_name") or "").strip()
            if not (build_name and floor_name and room_name):
                raise ApiError("请提供 room_code，或同时提供 build_name、floor_name 与 room_name")
            rooms = self.app_client.get_power_rooms(build_name, floor_name)
            matched = [r for r in rooms if room_name in (r.get("text") or "")]
            if not matched:
                raise ApiError(f"未在 {build_name} {floor_name} 找到匹配 {room_name!r} 的寝室")
            room_code = str(matched[0].get("value") or "")
        return self._call_app_with_auto_refresh(lambda: self.app_client.get_power_value(room_code))

    def _handle_payment_entries(self, args: dict[str, Any]) -> dict[str, Any]:
        fee_type = args.get("fee_type", "all")
        if fee_type == "all":
            entries = [e.to_dict() for e in CampusPaymentService.list_entries()]
        else:
            entries = [CampusPaymentService.get_entry(fee_type).to_dict()]
        result: dict[str, Any] = {"entries": entries}
        if args.get("resolve_network_links"):
            result["resolved_network_links"] = self._with_cas(
                lambda: CampusPaymentService.resolve_network_payment_links(self.cas_session)
            )
        return result

    def _handle_venue_query(self, args: dict[str, Any]) -> dict[str, Any]:
        client = VenueClient(token=args["token"])
        action = args.get("action", "scenes")
        payload = args.get("payload") or {}
        if action == "site_types":
            return client.get_site_types()
        if action == "scenes":
            return client.get_scenes()
        if action == "current_page":
            return client.get_current_venues(payload)
        if action == "reserve_records":
            return client.get_reserve_records(payload)
        raise ApiError(f"不支持的场馆查询动作: {action}")

    def handle_jsonrpc(self, request: dict[str, Any]) -> dict[str, Any] | None:
        """处理单条 JSON-RPC 2.0 请求，返回响应对象；通知消息返回 None。"""
        method = request.get("method")
        req_id = request.get("id")
        params = request.get("params") or {}

        # 通知类消息无需响应
        if req_id is None:
            return None

        if method == "initialize":
            client_proto = params.get("protocolVersion") or PROTOCOL_VERSION
            return {
                "jsonrpc": "2.0",
                "id": req_id,
                "result": {
                    "protocolVersion": client_proto,
                    "capabilities": {"tools": {"listChanged": False}},
                    "serverInfo": {"name": SERVER_NAME, "version": SERVER_VERSION},
                },
            }

        if method == "ping":
            return {"jsonrpc": "2.0", "id": req_id, "result": {}}

        if method == "tools/list":
            return {
                "jsonrpc": "2.0",
                "id": req_id,
                "result": {"tools": [spec.to_mcp_dict() for spec in self.tools.values()]},
            }

        if method == "tools/call":
            tool_name = params.get("name", "")
            arguments = params.get("arguments") or {}
            spec = self.tools.get(tool_name)
            if not spec:
                return {
                    "jsonrpc": "2.0",
                    "id": req_id,
                    "error": {"code": -32602, "message": f"未知工具: {tool_name}"},
                }
            try:
                output = spec.handler(arguments)
                return {
                    "jsonrpc": "2.0",
                    "id": req_id,
                    "result": {
                        "content": [
                            {"type": "text", "text": json.dumps(output, ensure_ascii=False, indent=2)}
                        ],
                        "isError": False,
                    },
                }
            except Exception as exc:
                return {
                    "jsonrpc": "2.0",
                    "id": req_id,
                    "result": {
                        "content": [
                            {
                                "type": "text",
                                "text": json.dumps({"error": str(exc)}, ensure_ascii=False),
                            }
                        ],
                        "isError": True,
                    },
                }

        return {
            "jsonrpc": "2.0",
            "id": req_id,
            "error": {"code": -32601, "message": f"不支持的方法: {method}"},
        }


def serve_stdio(app: CampusMcpApp | None = None, stdin: Any = None, stdout: Any = None) -> int:
    """运行标准输入输出的 JSON-RPC 2.0 MCP 服务循环。"""
    mcp_app = app or CampusMcpApp()
    in_stream = stdin or sys.stdin
    out_stream = stdout or sys.stdout

    while True:
        line = in_stream.readline()
        if not line:
            break
        stripped = line.strip()
        if not stripped:
            continue

        # 兼容 LSP 风格 Content-Length 帧头（若客户端采用该传输格式）
        if stripped.lower().startswith("content-length:"):
            length = int(stripped.split(":", 1)[1].strip())
            while True:
                hdr = in_stream.readline()
                if not hdr or not hdr.strip():
                    break
            payload_text = in_stream.read(length)
        else:
            payload_text = stripped

        try:
            req = json.loads(payload_text)
        except json.JSONDecodeError as exc:
            err_resp = {
                "jsonrpc": "2.0",
                "id": None,
                "error": {"code": -32700, "message": f"无效 JSON: {exc}"},
            }
            out_stream.write(json.dumps(err_resp, ensure_ascii=False) + "\n")
            out_stream.flush()
            continue

        resp = mcp_app.handle_jsonrpc(req)
        if resp is not None:
            out_stream.write(json.dumps(resp, ensure_ascii=False) + "\n")
            out_stream.flush()

    return 0


def main() -> int:
    if hasattr(sys.stdin, "reconfigure"):
        sys.stdin.reconfigure(encoding="utf-8")
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    return serve_stdio()


if __name__ == "__main__":
    raise SystemExit(main())
