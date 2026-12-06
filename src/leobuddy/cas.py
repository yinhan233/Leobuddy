"""华中农业大学统一身份认证（CAS SSO）会话管理器。"""

from __future__ import annotations

import http.cookiejar as cookielib
import json
import re
from typing import Any
from urllib.error import HTTPError, URLError
from urllib.parse import quote, urlencode, urljoin
from urllib.request import HTTPCookieProcessor, HTTPRedirectHandler, ProxyHandler, Request, build_opener

from .crypto import encrypt_cas_password

CAS_LOGIN_URL = "https://cas-paas.hzau.edu.cn/cas/login"
CAS_PUBLIC_KEY_URL = "https://cas-paas.hzau.edu.cn/cas/jwt/publicKey"


class CasAuthError(RuntimeError):
    """CAS 认证失败或需要人工二次验证（如验证码/短信 MFA）。"""


class _NoRedirectHandler(HTTPRedirectHandler):
    """阻止 urllib 自动跟随跳转，便于调用方读取 302 Location。"""

    def redirect_request(self, req, fp, code, msg, headers, newurl):  # noqa: D401
        return None


class CasSession:
    """维护 CAS 全局 TGC 与各校内子系统会话 Cookie 的轻量客户端。"""

    def __init__(self, timeout: float = 20.0, *, trust_env: bool = True) -> None:
        self.timeout = timeout
        self.cookie_jar = cookielib.CookieJar()
        proxy_handlers = [] if trust_env else [ProxyHandler({})]
        self.opener = build_opener(*proxy_handlers, HTTPCookieProcessor(self.cookie_jar))
        self._no_redirect_opener = build_opener(
            *proxy_handlers, HTTPCookieProcessor(self.cookie_jar), _NoRedirectHandler()
        )
        self.username: str = ""
        self.logged_in: bool = False

    def request(
        self,
        method: str,
        url: str,
        *,
        params: dict[str, Any] | None = None,
        data: bytes | None = None,
        headers: dict[str, str] | None = None,
        follow_redirects: bool = True,
    ) -> tuple[int, str, str]:
        """发送 HTTP 请求并返回 (status, final_url, body_text)。

        ``follow_redirects=False`` 时不自动跟随 3xx，final_url 返回 Location 指向的地址。
        """
        target = url
        if params:
            sep = "&" if "?" in target else "?"
            target = f"{target}{sep}{urlencode({k: '' if v is None else str(v) for k, v in params.items()})}"

        req_headers = {"User-Agent": "Mozilla/5.0"}
        if headers:
            req_headers.update(headers)

        req = Request(target, data=data, headers=req_headers, method=method.upper())
        opener = self.opener if follow_redirects else self._no_redirect_opener
        try:
            with opener.open(req, timeout=self.timeout) as resp:
                raw = resp.read().decode("utf-8", errors="replace")
                return resp.status, resp.geturl(), raw
        except HTTPError as exc:
            err_body = exc.read().decode("utf-8", errors="replace") if exc.fp else ""
            if not follow_redirects and exc.code in (301, 302, 303, 307, 308):
                location = exc.headers.get("Location") or target
                return exc.code, urljoin(target, location), err_body
            raise CasAuthError(f"HTTP {exc.code} ({target}): {err_body[:200]}") from exc
        except URLError as exc:
            raise CasAuthError(f"网络请求失败 ({target}): {exc.reason}") from exc

    def get_text(
        self,
        url: str,
        params: dict[str, Any] | None = None,
        headers: dict[str, str] | None = None,
        follow_redirects: bool = True,
    ) -> tuple[str, str]:
        """发起 GET 请求，返回 (final_url, text)。"""
        _, final_url, text = self.request(
            "GET", url, params=params, headers=headers, follow_redirects=follow_redirects
        )
        return final_url, text

    def get_json(self, url: str, params: dict[str, Any] | None = None, headers: dict[str, str] | None = None) -> Any:
        """发起 GET 请求并解析 JSON。"""
        h = {"Accept": "application/json"}
        if headers:
            h.update(headers)
        _, _, text = self.request("GET", url, params=params, headers=h)
        return json.loads(text)

    def post_json(
        self,
        url: str,
        body: dict[str, Any] | None = None,
        params: dict[str, Any] | None = None,
        headers: dict[str, str] | None = None,
    ) -> Any:
        """发起 JSON POST 请求并解析响应。"""
        h = {"Content-Type": "application/json; charset=utf-8", "Accept": "application/json"}
        if headers:
            h.update(headers)
        payload = json.dumps(body if body is not None else {}, ensure_ascii=False).encode("utf-8")
        _, _, text = self.request("POST", url, params=params, data=payload, headers=h)
        return json.loads(text)

    def login(self, username: str, password: str, service: str = "https://portal-paas.hzau.edu.cn/") -> str:
        """登录智慧狮山 CAS，返回最终跳转 URL。"""
        login_url = f"{CAS_LOGIN_URL}?service={quote(service, safe='')}"
        _, _, html = self.request("GET", login_url)

        exec_match = re.search(r'<input[^>]*name=["\']execution["\'][^>]*value=["\']([^"\']+)["\']', html)
        if not exec_match:
            # 已存在有效 TGC 会话时 CAS 可能直接 302 跳转至目标站点
            if "cas-paas.hzau.edu.cn/cas/login" not in _:
                self.username = username
                self.logged_in = True
                return _
            raise CasAuthError("未能从 CAS 登录页提取 execution 参数")

        execution = exec_match.group(1)
        _, _, pub_pem = self.request("GET", CAS_PUBLIC_KEY_URL)
        encoded_pwd = encrypt_cas_password(password, pub_pem)

        form_data = urlencode({
            "username": username,
            "password": encoded_pwd,
            "captcha": "",
            "currentMenu": "1",
            "failN": "-1",
            "mfaState": "",
            "execution": execution,
            "_eventId": "submit",
            "geolocation": "",
            "fpVisitorId": "",
            "submit1": "Login1",
        }).encode("utf-8")

        _, final_url, resp_html = self.request(
            "POST",
            login_url,
            data=form_data,
            headers={"Content-Type": "application/x-www-form-urlencoded"},
        )

        if "cas-paas.hzau.edu.cn/cas/login" in final_url:
            if "动态码" in resp_html or "mfa" in resp_html.lower():
                raise CasAuthError("CAS 登录触发短信/二次验证，请在浏览器完成验证")
            if "验证码" in resp_html and "isCaptchaShow = true" in resp_html:
                raise CasAuthError("CAS 登录触发图形验证码，请稍后重试或在浏览器完成登录")
            err_match = re.search(r'id="loginError1"[^>]*>(.*?)</div>', resp_html, re.S)
            detail = re.sub(r"<[^>]+>", "", err_match.group(1)).strip() if err_match else "用户名、密码错误或被风控拦截"
            raise CasAuthError(f"CAS 登录未跳转: {detail or '认证失败'}")

        self.username = username
        self.logged_in = True
        return final_url
