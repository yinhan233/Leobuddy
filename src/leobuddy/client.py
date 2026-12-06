"""华中农业大学「狮山有你」后端 v2 标准化轻量客户端。"""

from __future__ import annotations

from dataclasses import dataclass
import datetime as dt
import json
from pathlib import Path
from typing import Any
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import ProxyHandler, Request, build_opener, urlopen

from .crypto import encrypt_password

DEFAULT_BASE_URL = "https://lion.hzau.edu.cn/app/v2"
PORT_CHECK_URL = "https://lion.hzau.edu.cn/port"


class ApiError(RuntimeError):
    """接口调用或业务状态异常。"""

    def __init__(self, message: str, code: int | None = None, raw: dict[str, Any] | None = None):
        super().__init__(message)
        self.code = code
        self.raw = raw or {}


class MfaRequiredError(ApiError):
    """账号触发短信二次验证（code == 22）。"""

    def __init__(self, session_id: str, phone: str, raw: dict[str, Any]):
        super().__init__("需要短信验证码进行二次验证", code=22, raw=raw)
        self.session_id = session_id
        self.phone = phone


@dataclass
class ApiResponse:
    """统一接口响应封装，对应客户端 ApiResp。"""

    code: int | None
    msg: str | None
    token: str | None
    data: Any
    raw: dict[str, Any]

    @property
    def is_success(self) -> bool:
        return self.code == 2

    @property
    def is_mfa(self) -> bool:
        return self.code == 22

    @property
    def is_portal_expired(self) -> bool:
        return self.code == 23

    @classmethod
    def from_json(cls, payload: dict[str, Any]) -> "ApiResponse":
        raw_data = payload.get("data")
        if isinstance(raw_data, str):
            try:
                raw_data = json.loads(raw_data)
            except json.JSONDecodeError:
                pass
        return cls(
            code=payload.get("code"),
            msg=payload.get("msg"),
            token=payload.get("token"),
            data=raw_data,
            raw=payload,
        )


class CampusClient:
    """零第三方依赖的校园生活接口客户端。"""

    def __init__(
        self,
        base_url: str = DEFAULT_BASE_URL,
        timeout: float = 30.0,
        session_path: str | Path | None = None,
        *,
        trust_env: bool = True,
    ) -> None:
        self.base_url = base_url.rstrip("/")
        self.timeout = timeout
        self._direct_opener = None if trust_env else build_opener(ProxyHandler({}))
        self.session_path = Path(session_path) if session_path else None
        self.username: str = ""
        self.portal_token: str = ""
        self.jwxt_token: str = ""
        self.expire_at: int = 0
        if self.session_path and self.session_path.exists():
            self.load_session()

    def load_session(self) -> None:
        """从本地文件加载会话令牌（不含明文密码）。"""
        if not self.session_path or not self.session_path.exists():
            return
        payload = json.loads(self.session_path.read_text(encoding="utf-8"))
        self.username = payload.get("username", "")
        self.portal_token = payload.get("portal_token", "")
        self.jwxt_token = payload.get("jwxt_token", "")
        self.expire_at = int(payload.get("expire_at") or 0)

    def save_session(self) -> None:
        """保存会话令牌到本地（不含明文密码）。"""
        if not self.session_path:
            return
        self.session_path.parent.mkdir(parents=True, exist_ok=True)
        data = {
            "username": self.username,
            "portal_token": self.portal_token,
            "jwxt_token": self.jwxt_token,
            "expire_at": self.expire_at,
        }
        self.session_path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")

    def clear_session(self) -> None:
        """清空内存和本地持久化的会话信息。"""
        self.portal_token = ""
        self.jwxt_token = ""
        self.expire_at = 0
        if self.session_path and self.session_path.exists():
            self.session_path.unlink()

    def _request_json(
        self,
        method: str,
        path: str,
        params: dict[str, Any] | None = None,
        body: dict[str, Any] | None = None,
    ) -> ApiResponse:
        url = f"{self.base_url}{path}"
        headers = {"Accept": "application/json"}
        data_bytes: bytes | None = None

        if params:
            query = urlencode({k: "" if v is None else str(v) for k, v in params.items()})
            url = f"{url}?{query}"

        if method.upper() == "POST":
            headers["Content-Type"] = "application/json; charset=utf-8"
            data_bytes = json.dumps(body if body is not None else {}, ensure_ascii=False).encode("utf-8")

        req = Request(url, data=data_bytes, headers=headers, method=method.upper())
        try:
            open_request = self._direct_opener.open if self._direct_opener else urlopen
            with open_request(req, timeout=self.timeout) as resp:
                status = resp.status
                raw_text = resp.read().decode("utf-8", errors="replace")
        except HTTPError as exc:
            raise ApiError(f"HTTP {exc.code}: {url}") from exc
        except URLError as exc:
            raise ApiError(f"网络请求失败 ({url}): {exc.reason}") from exc

        if status != 200:
            raise ApiError(f"HTTP 状态异常 {status}: {url}")

        try:
            parsed = json.loads(raw_text)
        except json.JSONDecodeError as exc:
            raise ApiError(f"响应不是有效 JSON: {raw_text[:200]}") from exc

        if not isinstance(parsed, dict):
            raise ApiError(f"响应顶层格式异常: {type(parsed).__name__}")
        return ApiResponse.from_json(parsed)

    def check_connect(self, timeout: float = 6.0) -> tuple[bool, str]:
        """检测校园网连通性（GET /port）。"""
        req = Request(PORT_CHECK_URL, method="GET")
        try:
            with urlopen(req, timeout=timeout) as resp:
                return True, resp.read().decode("utf-8", errors="replace").strip()
        except Exception as exc:
            return False, str(exc)

    def _apply_login_resp(self, username: str, resp: ApiResponse) -> dict[str, Any]:
        if resp.is_mfa:
            data = resp.data if isinstance(resp.data, dict) else {}
            session_id = data.get("sessionId") or ""
            phone = data.get("phone") or ""
            raise MfaRequiredError(session_id=session_id, phone=phone, raw=resp.raw)
        if not resp.is_success:
            raise ApiError(resp.msg or "登录失败", code=resp.code, raw=resp.raw)

        data = resp.data if isinstance(resp.data, dict) else {}
        portal_token = data.get("portalToken") or ""
        if not portal_token:
            raise ApiError("登录成功但未返回 portalToken", code=resp.code, raw=resp.raw)

        self.username = username
        self.portal_token = portal_token
        self.jwxt_token = ""
        self.expire_at = int(data.get("expireAt") or 0)
        self.save_session()
        return data

    def login(self, username: str, password: str) -> dict[str, Any]:
        """使用学号与明文密码登录（自动 RSA 加密），需要短信验证时抛出 MfaRequiredError。"""
        encrypted = encrypt_password(password)
        resp = self._request_json(
            "POST",
            "/bind",
            body={"username": username, "password": encrypted, "type": 1},
        )
        return self._apply_login_resp(username, resp)

    def send_sms_code(self, session_id: str) -> ApiResponse:
        """触发 MFA 短信验证码发送。"""
        resp = self._request_json("POST", "/sendCode", body={"sessionId": session_id})
        if not resp.is_success:
            raise ApiError(resp.msg or "验证码发送失败", code=resp.code, raw=resp.raw)
        return resp

    def submit_sms_code(self, username: str, session_id: str, sms_code: str) -> dict[str, Any]:
        """提交 MFA 短信验证码完成登录。"""
        resp = self._request_json(
            "POST",
            "/submitCode",
            body={"sessionId": session_id, "smsCode": sms_code},
        )
        return self._apply_login_resp(username, resp)

    def revoke(self) -> ApiResponse | None:
        """注销当前登录会话并清理本地凭据。"""
        resp = None
        if self.username and self.portal_token:
            resp = self._request_json(
                "POST",
                "/revoke",
                body={"username": self.username, "portalToken": self.portal_token},
            )
        self.clear_session()
        return resp

    def _require_auth(self) -> None:
        if not self.username or not self.portal_token:
            raise ApiError("尚未登录或缺少 portalToken，请先调用 login()")

    def _post_authed(
        self,
        path: str,
        payload: dict[str, Any],
        with_jwxt: bool = False,
    ) -> ApiResponse:
        self._require_auth()
        req_body = dict(payload)
        req_body["username"] = self.username
        req_body["portalToken"] = self.portal_token
        if with_jwxt:
            req_body["yhm"] = self.username
            req_body["jwxtToken"] = self.jwxt_token

        resp = self._request_json("POST", path, body=req_body)
        if resp.token:
            self.jwxt_token = resp.token
            self.save_session()

        if resp.is_portal_expired:
            raise ApiError("portalToken 已过期（code=23），请重新登录", code=resp.code, raw=resp.raw)
        if not resp.is_success:
            raise ApiError(resp.msg or f"请求失败: {path}", code=resp.code, raw=resp.raw)
        return resp

    def get_score(self, xnm: str = "0", xqm: str = "0") -> list[dict[str, Any]]:
        """查询成绩。xnm 为起始年份如 '2025' 或 '0'（全部）；xqm 为 '0'/'1'/'2'。"""
        resp = self._post_authed("/score", {"xnm": str(xnm), "xqm": str(xqm)}, with_jwxt=True)
        return resp.data if isinstance(resp.data, list) else []

    def get_exam(self, xnm: str = "0", xqm: str = "0") -> list[dict[str, Any]]:
        """查询考试安排。参数同 get_score。"""
        resp = self._post_authed("/exam", {"xnm": str(xnm), "xqm": str(xqm)}, with_jwxt=True)
        return resp.data if isinstance(resp.data, list) else []

    def get_timetable(self, year: int, term: int) -> dict[str, Any]:
        """查询课表。例如 2025-2026 学年第 1 学期对应 year=2026, term=1。"""
        resp = self._post_authed(
            "/timetable",
            {"year": str(year), "term": str(term)},
            with_jwxt=True,
        )
        return resp.data if isinstance(resp.data, dict) else {}

    def get_southlake(self) -> dict[str, Any]:
        """查询南湖跑（校园跑）学期统计信息。"""
        resp = self._post_authed("/southlake", {}, with_jwxt=False)
        return resp.data if isinstance(resp.data, dict) else {}

    def get_power_rooms(self, build_name: str, floor_name: str) -> list[dict[str, Any]]:
        """免登录查询宿舍房间代码列表。"""
        resp = self._request_json(
            "GET",
            "/power/rooms",
            params={"buildName": build_name, "floorName": floor_name},
        )
        if not resp.is_success:
            raise ApiError(resp.msg or "查询寝室列表失败", code=resp.code, raw=resp.raw)
        return resp.data if isinstance(resp.data, list) else []

    def get_power_value(self, room_code: str) -> dict[str, Any]:
        """查询指定寝室剩余电量。"""
        resp = self._post_authed("/power/value", {"code": room_code}, with_jwxt=False)
        return resp.data if isinstance(resp.data, dict) else {}

    def get_free_rooms(self, date_str: str | None = None, site_name: str = "一教1") -> list[list[int]]:
        """免登录查询空教室矩阵（date_str 格式 YYYY-MM-DD）。"""
        if not date_str:
            date_str = dt.date.today().strftime("%Y-%m-%d")
        resp = self._request_json(
            "GET",
            "/freeroom",
            params={"dateStr": date_str, "siteName": site_name},
        )
        if not resp.is_success:
            raise ApiError(resp.msg or "查询空教室失败", code=resp.code, raw=resp.raw)
        return resp.data if isinstance(resp.data, list) else []

    def search_books(self, keyword: str, search_type: str = "wrd", page: int = 1) -> dict[str, Any]:
        """免登录检索图书馆藏书（search_type: wrd/wti/wau）。"""
        resp = self._request_json(
            "GET",
            "/library/books",
            params={"kw": keyword, "searchType": search_type, "page": page},
        )
        if not resp.is_success:
            raise ApiError(resp.msg or "检索图书失败", code=resp.code, raw=resp.raw)
        return resp.data if isinstance(resp.data, dict) else {}

    def get_guides(self) -> list[dict[str, Any]]:
        """免登录获取校园指南列表（适合作为服务连通性健康检查）。"""
        resp = self._request_json("GET", "/guide/list")
        if not resp.is_success:
            raise ApiError(resp.msg or "获取指南列表失败", code=resp.code, raw=resp.raw)
        return resp.data if isinstance(resp.data, list) else []
