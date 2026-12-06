"""学费、网费、电费缴费入口与支付渠道跳转链接。

本模块只负责登录后解析或拼接**官方缴费/支付入口链接**，不会提交支付订单、
不会代扣款，也不保存任何支付凭据。真实支付需要用户在官方页面或企业微信内手动确认。
"""

from __future__ import annotations

from dataclasses import asdict, dataclass
from html.parser import HTMLParser
import re
from typing import Any
from urllib.parse import quote, urljoin

from .cas import CasAuthError, CasSession


@dataclass(frozen=True)
class PaymentChannel:
    """单个缴费渠道的跳转方式。"""

    key: str
    name: str
    url: str
    mode: str
    note: str = ""

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)


@dataclass(frozen=True)
class PaymentEntry:
    """一类费用的缴费入口及可用渠道。"""

    fee_type: str
    name: str
    entry_url: str
    requires_login: bool
    channels: tuple[PaymentChannel, ...]
    note: str = ""

    def to_dict(self) -> dict[str, Any]:
        return {
            "fee_type": self.fee_type,
            "name": self.name,
            "entry_url": self.entry_url,
            "requires_login": self.requires_login,
            "channels": [channel.to_dict() for channel in self.channels],
            "note": self.note,
        }


class _PaymentLinkParser(HTMLParser):
    """收集页面中可能承载支付跳转的链接属性。"""

    def __init__(self) -> None:
        super().__init__()
        self.refs: list[str] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        attr_map = dict(attrs)
        for key in ("href", "action", "data-url", "data-href", "onclick"):
            value = attr_map.get(key)
            if value:
                self.refs.append(value)


_PAY_URL_RE = re.compile(
    r"""https?://[^\s'"<>]+|/[A-Za-z0-9_\-/]*(?:alipay|wechat|weixin|wxpay|pay)[A-Za-z0-9_\-/?.=&%]*""",
    re.I,
)


def extract_payment_links(html: str, base_url: str) -> list[str]:
    """从 HTML 中提取支付宝/微信/支付相关链接，并转换为绝对地址。"""
    parser = _PaymentLinkParser()
    parser.feed(html)
    parser.close()

    links: list[str] = []
    for ref in parser.refs:
        for match in _PAY_URL_RE.findall(ref):
            absolute = urljoin(base_url, match).strip()
            if absolute and absolute not in links:
                links.append(absolute)
    return links


class CampusPaymentService:
    """华农学费、网费、电费缴费入口与渠道跳转。"""

    ZIZHU_BASE = "https://zizhu.hzau.edu.cn"
    SDGL_MOBILE = "https://sdgl.hzau.edu.cn/mobile/"
    JCCPAY_BASE = "http://jccpay.hzau.edu.cn/"

    WECOM_APP_ID = "wxc0d5e05946cff6e1"
    WECOM_AGENT_ID = "1000143"
    WECOM_REDIRECT = "https://sdgl.hzau.edu.cn/mobile/pages/preposition"

    @classmethod
    def build_wecom_oauth_url(cls) -> str:
        """构造电控缴费的企业微信 OAuth 入口（需在企业微信客户端内打开）。"""
        redirect = quote(cls.WECOM_REDIRECT, safe="")
        return (
            "https://open.weixin.qq.com/connect/oauth2/authorize"
            f"?appid={cls.WECOM_APP_ID}"
            f"&redirect_uri={redirect}"
            "&response_type=code&scope=snsapi_base"
            f"&agentid={cls.WECOM_AGENT_ID}"
            "&state=qywx#wechat_redirect"
        )

    @classmethod
    def list_entries(cls) -> list[PaymentEntry]:
        """返回学费、网费、电费的官方缴费入口。"""
        return [
            PaymentEntry(
                fee_type="tuition",
                name="学费",
                entry_url=cls.JCCPAY_BASE,
                requires_login=True,
                channels=(
                    PaymentChannel(
                        key="alipay",
                        name="支付宝",
                        url=cls.JCCPAY_BASE,
                        mode="portal_select",
                        note="登录统一支付平台后，在待缴项目收银台选择支付宝（以实际收银台为准）",
                    ),
                    PaymentChannel(
                        key="wechat",
                        name="微信",
                        url=cls.JCCPAY_BASE,
                        mode="portal_select",
                        note="登录统一支付平台后，在待缴项目收银台选择微信（以实际收银台为准）",
                    ),
                ),
                note="登录含账号、密码与图形验证码，无法纯自动化完成；客户端只返回官方入口",
            ),
            PaymentEntry(
                fee_type="network",
                name="网费",
                entry_url=f"{cls.ZIZHU_BASE}/pays",
                requires_login=True,
                channels=(
                    PaymentChannel(
                        key="alipay",
                        name="支付宝",
                        url=f"{cls.ZIZHU_BASE}/pay/alipay",
                        mode="direct_link",
                        note="CAS 登录后由网络自助服务跳转支付宝；未登录时 302 到 /login",
                    ),
                    PaymentChannel(
                        key="wecom",
                        name="企业微信",
                        url=f"{cls.ZIZHU_BASE}/pays",
                        mode="app_entry",
                        note="企业微信 > 工作台 > 缴费 > 网络缴费",
                    ),
                ),
                note="CAS 登录后解析 /pays 页面中的渠道链接；不自动发起支付",
            ),
            PaymentEntry(
                fee_type="electricity",
                name="电费",
                entry_url=cls.SDGL_MOBILE,
                requires_login=True,
                channels=(
                    PaymentChannel(
                        key="wecom",
                        name="企业微信（微信支付）",
                        url=cls.build_wecom_oauth_url(),
                        mode="oauth_redirect",
                        note="企业微信 OAuth 授权后进入宿舍电控充值页，由微信支付完成缴费",
                    ),
                ),
                note="电控移动端使用企业微信 OAuth + Token 鉴权，充值页为 pages/topUpPayment/CN/index",
            ),
        ]

    @classmethod
    def get_entry(cls, fee_type: str) -> PaymentEntry:
        """按费用类型获取缴费入口，支持 tuition/network/electricity。"""
        key = fee_type.strip().lower()
        for entry in cls.list_entries():
            if entry.fee_type == key:
                return entry
        valid = ", ".join(item.fee_type for item in cls.list_entries())
        raise ValueError(f"未知费用类型: {fee_type!r}，可选值: {valid}")

    @classmethod
    def resolve_network_payment_links(cls, cas: CasSession) -> dict[str, Any]:
        """CAS 登录后解析网络自助服务充值页，返回支付宝/微信等跳转链接。

        只读取 /pays 的响应或 302 Location，不跟随进入支付收银台，避免生成待支付订单。
        """
        if not cas.logged_in:
            raise CasAuthError("请先调用 CasSession.login() 完成统一身份认证")

        cas.get_text(f"{cls.ZIZHU_BASE}/sso/ids")
        status, target_url, html = cas.request(
            "GET", f"{cls.ZIZHU_BASE}/pays", follow_redirects=False
        )
        if status in (301, 302, 303, 307, 308):
            if "/login" in target_url:
                raise CasAuthError("网络自助服务未建立登录会话，请检查 CAS 登录状态")
            links = [target_url]
            followed = False
        else:
            links = extract_payment_links(html, target_url)
            followed = True

        alipay = [url for url in links if "alipay" in url.lower()]
        wechat = [
            url
            for url in links
            if any(key in url.lower() for key in ("wechat", "weixin", "wxpay"))
        ]
        if not alipay:
            alipay = [f"{cls.ZIZHU_BASE}/pay/alipay"]
        return {
            "url": target_url,
            "status": status,
            "followed": followed,
            "alipay": alipay,
            "wechat": wechat,
            "links": links,
        }
