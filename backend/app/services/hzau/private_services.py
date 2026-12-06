from __future__ import annotations

import asyncio
from copy import copy
import re
import sys
from typing import Any
from urllib.parse import urlparse

from app.core.cache import hzau_session_cache
from app.core.config import BACKEND_ROOT, settings
from app.db.models import User
from app.services.hzau.client import PortalSessionExpired, portal_session_id

# The existing campus SDK lives next to backend/, and is also used by scripts/mcp_server.py.
sys.path.insert(0, str(BACKEND_ROOT.parent / "src"))

from leobuddy.cas import CasSession  # noqa: E402
from leobuddy.client import ApiError, CampusClient, MfaRequiredError  # noqa: E402
from leobuddy.portal_services import PortalServicesClient  # noqa: E402


PORTAL_TOOL_METHODS = {
    "campus_health_test_scores": "get_health_test_scores",
    "campus_health_pe_scores": "get_health_pe_scores",
    "campus_health_lake_run": "get_health_lake_run",
    "campus_health_test_orders": "get_health_test_orders",
    "campus_network_overview": "get_network_overview",
    "campus_finance_overview": "get_finance_overview",
    "campus_leave_services": "get_xgxt_services",
    "campus_leave_applications": "get_xgxt_my_applications",
}


def _user_session(user: User) -> dict[str, Any]:
    return hzau_session_cache.get(portal_session_id(user.user_id))


class _BoundCasSession(CasSession):
    def request(self, *args: Any, **kwargs: Any) -> tuple[int, str, str]:
        response = super().request(*args, **kwargs)
        url = urlparse(response[1])
        if url.hostname == "cas-paas.hzau.edu.cn" and url.path.rstrip("/") == "/cas/login":
            raise PortalSessionExpired("校园会话已失效，请重新登录校园账号。")
        return response


async def query_portal_service(tool: str, user: User, **arguments: Any) -> Any:
    session = _user_session(user)

    def fetch() -> Any:
        cas = _BoundCasSession(timeout=settings.hzau_request_timeout, trust_env=False)
        for cookie in session["cookies"].jar:
            cas.cookie_jar.set_cookie(copy(cookie))
        cas.username = user.student_no
        cas.logged_in = True
        client = PortalServicesClient(cas)
        return getattr(client, PORTAL_TOOL_METHODS[tool])(**arguments)

    return await asyncio.to_thread(fetch)


class CampusAppNotConnected(RuntimeError):
    pass


async def connect_campus_app(user: User, password: str) -> dict[str, Any]:
    session = _user_session(user)
    client = CampusClient(timeout=settings.hzau_request_timeout, trust_env=False)
    session.pop("app_mfa", None)
    try:
        await asyncio.to_thread(client.login, user.student_no, password)
    except MfaRequiredError as exc:
        session["app_mfa"] = (client, exc.session_id)
        return {"status": "mfa_required"}
    session["app_client"] = client
    return {"status": "connected"}


async def campus_app_sms(user: User, code: str = "") -> dict[str, Any]:
    session = _user_session(user)
    pending = session.get("app_mfa")
    if not pending:
        raise CampusAppNotConnected("请先连接狮山有你。")
    client, challenge = pending
    if not code:
        await asyncio.to_thread(client.send_sms_code, challenge)
        return {"status": "sent"}
    await asyncio.to_thread(client.submit_sms_code, user.student_no, challenge, code)
    session["app_client"] = client
    session.pop("app_mfa", None)
    return {"status": "connected"}


async def query_southlake(user: User) -> dict[str, Any]:
    return await _with_campus_app(user, lambda client: client.get_southlake())


async def query_bound_dorm_power(user: User, arguments: dict[str, Any]) -> dict[str, Any]:
    def fetch(client: CampusClient) -> dict[str, Any]:
        code = str(arguments.get("room_code") or "").strip()
        if not code:
            building = str(arguments.get("build_name") or "").strip()
            floor = str(arguments.get("floor_name") or "").strip()
            room = str(arguments.get("room_name") or "").strip()
            if not (building and floor and room):
                raise ValueError("请先绑定楼栋、楼层和房间号。")
            rooms = client.get_power_rooms(building, floor)
            for row in rooms:
                label = str(row.get("text") or "").strip()
                if room == label or re.search(rf"(?<!\d){re.escape(room)}\s*$", label):
                    code = str(row.get("value") or "")
                    break
            if not code:
                raise ValueError("该楼栋和楼层未找到房间，请核对寝室信息。")
        return client.get_power_value(code)

    return await _with_campus_app(user, fetch)


async def _with_campus_app(user: User, fetch) -> dict[str, Any]:
    session = _user_session(user)
    client = session.get("app_client")
    if not client:
        raise CampusAppNotConnected("请先连接狮山有你，再查询个人数据。")
    try:
        return await asyncio.to_thread(fetch, client)
    except ApiError as exc:
        if exc.code == 23:
            session.pop("app_client", None)
            raise CampusAppNotConnected("狮山有你会话已过期，请重新连接。") from exc
        raise
