"""华中农业大学信息门户及校内常用生活服务客户端模块。"""

from __future__ import annotations

from html.parser import HTMLParser
import hashlib
import json
import secrets
import time
from typing import Any
from urllib.parse import urlencode
from urllib.request import Request, urlopen

from .cas import CasAuthError, CasSession


class _TableParser(HTMLParser):
    """通用 HTML 表格解析器，提取页面中所有表格的二维文本行。"""

    def __init__(self) -> None:
        super().__init__()
        self.tables: list[list[list[str]]] = []
        self._cur_table: list[list[str]] | None = None
        self._cur_row: list[str] | None = None
        self._cur_cell: list[str] | None = None

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        t = tag.lower()
        if t == "table":
            self._cur_table = []
        elif t == "tr" and self._cur_table is not None:
            self._cur_row = []
        elif t in ("td", "th") and self._cur_row is not None:
            self._cur_cell = []
        elif t == "br" and self._cur_cell is not None:
            self._cur_cell.append(" ")

    def handle_data(self, data: str) -> None:
        if self._cur_cell is not None:
            self._cur_cell.append(data)

    def handle_endtag(self, tag: str) -> None:
        t = tag.lower()
        if t in ("td", "th") and self._cur_cell is not None and self._cur_row is not None:
            text = " ".join("".join(self._cur_cell).split())
            self._cur_row.append(text)
            self._cur_cell = None
        elif t == "tr" and self._cur_row is not None and self._cur_table is not None:
            if any(cell for cell in self._cur_row):
                self._cur_table.append(self._cur_row)
            self._cur_row = None
        elif t == "table" and self._cur_table is not None:
            if self._cur_table:
                self.tables.append(self._cur_table)
            self._cur_table = None


def parse_html_tables(html: str) -> list[list[list[str]]]:
    """解析 HTML 字符串中的全部表格。"""
    parser = _TableParser()
    parser.feed(html)
    return parser.tables


def _public_json(url: str, method: str = "GET", body: dict[str, Any] | None = None, timeout: float = 15.0) -> Any:
    headers = {"User-Agent": "Mozilla/5.0", "Accept": "application/json"}
    data = None
    if body is not None:
        headers["Content-Type"] = "application/json; charset=utf-8"
        data = json.dumps(body, ensure_ascii=False).encode("utf-8")
    req = Request(url, data=data, headers=headers, method=method.upper())
    with urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8", errors="replace"))


class CampusPublicServices:
    """免登录即可调用的校园公共实时接口（校巴、充电桩）。"""

    @staticmethod
    def get_bus_routes() -> list[dict[str, Any]]:
        """查询全部校巴线路及站点（car.hzau.edu.cn）。"""
        res = _public_json("https://car.hzau.edu.cn/api/routeStation/getAllStation")
        return res.get("data") or []

    @staticmethod
    def get_online_buses() -> list[dict[str, Any]]:
        """查询当前在线运行校巴的实时位置、车牌号与车速。"""
        res = _public_json("https://car.hzau.edu.cn/api/base/homeMap/statOnlineVehicles", method="POST", body={})
        return res.get("data") or []

    @staticmethod
    def get_campus_scenery() -> list[dict[str, Any]]:
        """查询校园地标/站点参考坐标。"""
        res = _public_json("https://car.hzau.edu.cn/api/base/scenery/all?status=0")
        return res.get("data") or []

    @staticmethod
    def get_charger_status(group_keyword: str = "") -> dict[str, Any]:
        """查询校园充电桩实时空闲状态，支持按区域/楼栋关键字筛选。"""
        res = _public_json("https://bus.hzau.edu.cn/cdz/api/status")
        devices = res.get("devices") or []
        if group_keyword:
            kw = group_keyword.strip()
            devices = [
                d for d in devices
                if kw in (d.get("group") or "") or kw in (d.get("name") or "")
            ]
        total_ports = sum(int(d.get("count") or 0) for d in devices)
        free_ports = sum(int(d.get("free") or 0) for d in devices)
        return {
            "device_count": len(devices),
            "total_ports": total_ports,
            "free_ports": free_ports,
            "server_time": res.get("server_time"),
            "devices": devices,
        }

    @staticmethod
    def get_charger_places() -> dict[str, list[float]]:
        """获取充电桩所在楼栋的经纬度点位字典。"""
        return _public_json("https://bus.hzau.edu.cn/cdz/map-places.json?v=2")


class VenueClient:
    """智慧场馆（zhcg.hzau.edu.cn）签名与只读/预约接口封装。"""

    APP_ID = "1497016617475903488"
    BASE_URL = "https://zhcg.hzau.edu.cn/site"

    @staticmethod
    def derive_sign_key() -> str:
        """还原智慧场馆前端签名密钥。"""
        alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
        mid = (
            alphabet[28] + alphabet[56] + alphabet[52]
            + alphabet[27] + alphabet[29] + alphabet[60] + alphabet[28]
        )
        t = "752769392d3907"
        a = "".join(t[i] for i in range(0, len(t), 2))
        r = [t[i] for i in range(1, len(t), 2)]
        c = [7, 6, 7, 5, 3, 5]
        c.reverse()
        i_arr = [7, 2, 9, 2, 2]
        u = "".join(str(c[k]) + (str(i_arr[k]) if k < len(i_arr) else "") for k in range(len(c)))
        r.reverse()
        s = "".join(a[k] + r[k] for k in range(len(r)))
        return u + mid + s

    @classmethod
    def build_sign_params(cls) -> dict[str, Any]:
        """生成单次请求所需的 appId/timeStamp/nonce/sign 查询参数。"""
        chars = "ABCDEFGHJKMNPQRSTWXYZabcdefhijkmnprstwxyz0123456789"
        nonce = "".join(secrets.choice(chars) for _ in range(32))
        ts = int(time.time() * 1000)
        raw = f"appId={cls.APP_ID}&nonce={nonce}&timeStamp={ts}&key={cls.derive_sign_key()}"
        sign = hashlib.md5(raw.encode("utf-8")).hexdigest()
        return {"appId": cls.APP_ID, "timeStamp": ts, "nonce": nonce, "sign": sign}

    def __init__(self, token: str = "") -> None:
        self.token = token

    def _request(self, method: str, path: str, body: dict[str, Any] | None = None) -> dict[str, Any]:
        params = urlencode(self.build_sign_params())
        url = f"{self.BASE_URL}{path}?{params}"
        headers = {
            "User-Agent": "Mozilla/5.0",
            "Accept": "application/json",
            "Language-Set": "zh_CN",
        }
        if self.token:
            headers["token"] = self.token
        data = None
        if method.upper() == "POST":
            headers["Content-Type"] = "application/json; charset=utf-8"
            data = json.dumps(body if body is not None else {}, ensure_ascii=False).encode("utf-8")
        req = Request(url, data=data, headers=headers, method=method.upper())
        with urlopen(req, timeout=15) as resp:
            return json.loads(resp.read().decode("utf-8", errors="replace"))

    def get_banners(self) -> dict[str, Any]:
        """查询场馆首页横幅（无需登录token，仅校验签名）。"""
        return self._request("GET", "/api/ms/banner/list")

    def get_site_types(self) -> dict[str, Any]:
        """查询场馆类型列表（需登录 token）。"""
        return self._request("GET", "/api/site/siteType")

    def get_scenes(self) -> dict[str, Any]:
        """查询开放预约的运动场馆场景列表（需登录 token）。"""
        return self._request("GET", "/api/site/scene/list")

    def get_current_venues(self, payload: dict[str, Any]) -> dict[str, Any]:
        """查询当日可预约场地分页（需登录 token）。"""
        return self._request("POST", "/api/reserve/current/page", payload)

    def get_reserve_records(self, payload: dict[str, Any] | None = None) -> dict[str, Any]:
        """查询个人场馆预约记录（需登录 token）。"""
        return self._request("POST", "/api/reserve/reserveRecord", payload or {})


class PortalServicesClient:
    """基于统一身份认证 CAS 会话的校内常用服务只读查询客户端。"""

    def __init__(self, cas: CasSession) -> None:
        self.cas = cas
        self._sso_ready: set[str] = set()

    def _ensure_logged_in(self) -> None:
        if not self.cas.logged_in:
            raise CasAuthError("请先调用 CasSession.login() 完成统一身份认证")

    def _ensure_sso(self, key: str, service_url: str) -> None:
        self._ensure_logged_in()
        if key not in self._sso_ready:
            self.cas.get_text(f"https://cas-paas.hzau.edu.cn/cas/login?service={service_url}")
            self._sso_ready.add(key)

    # ---- 1. 健康云（tygl.hzau.edu.cn） ----
    def _fetch_health_page(self, title: str, year: str = "") -> tuple[str, list[list[list[str]]]]:
        self._ensure_sso("tygl", "https://tygl.hzau.edu.cn/")
        params: dict[str, str] = {"module": "stu", "title": title}
        if year:
            params["year"] = year
        _, html = self.cas.get_text("https://tygl.hzau.edu.cn/main.php", params=params)
        return html, parse_html_tables(html)

    @staticmethod
    def parse_health_test_tables(tables: list[list[list[str]]]) -> dict[str, Any]:
        """从健康云体测页面表格提取结构化总评与单项成绩。"""
        summary: dict[str, str] = {}
        items: list[dict[str, str]] = []
        for tbl in tables:
            if not tbl:
                continue
            header = tbl[0]
            if header == ["项目", "成绩", "得分", "等级", "项目", "成绩", "得分", "等级"]:
                for row in tbl[1:]:
                    for offset in (0, 4):
                        if len(row) >= offset + 4 and row[offset]:
                            items.append({
                                "item": row[offset],
                                "result": row[offset + 1],
                                "score": row[offset + 2],
                                "level": row[offset + 3],
                            })
            elif any(k in header for k in ("测试年度", "成绩", "等级")):
                for row in tbl:
                    for i in range(0, len(row) - 1, 2):
                        if row[i]:
                            summary[row[i]] = row[i + 1]
        return {"summary": summary, "items": items}

    def get_health_test_scores(self, year: str = "") -> dict[str, Any]:
        """查询健康云体质测试成绩（stu_ht_score），返回总评、单项列表与原始表格。"""
        html, tables = self._fetch_health_page("stu_ht_score", year=year)
        parsed = self.parse_health_test_tables(tables)
        return {
            "title": "stu_ht_score",
            "year": year,
            "summary": parsed["summary"],
            "items": parsed["items"],
            "tables": tables,
            "html_length": len(html),
        }

    def get_health_pe_scores(self) -> dict[str, Any]:
        """查询健康云体育课成绩（stu_pe_score）。"""
        html, tables = self._fetch_health_page("stu_pe_score")
        return {"title": "stu_pe_score", "tables": tables, "html_length": len(html)}

    def get_health_lake_run(self) -> dict[str, Any]:
        """查询健康云课外锻炼/环湖跑记录（stu_sun_score）。"""
        html, tables = self._fetch_health_page("stu_sun_score")
        return {"title": "stu_sun_score", "tables": tables, "html_length": len(html)}

    def get_health_test_orders(self) -> dict[str, Any]:
        """查询健康云体测预约状态（stu_ht_order）。"""
        html, tables = self._fetch_health_page("stu_ht_order")
        return {"title": "stu_ht_order", "tables": tables, "html_length": len(html)}

    # ---- 2. 新学工请假系统（bkxgxt.hzau.edu.cn） ----
    def _ensure_xgxt_session(self) -> None:
        self._ensure_sso("xgxt", "https://bkxgxt.hzau.edu.cn/zftal-xgxt-web/xtgl/login/ssoLogin.zf")

    def get_xgxt_services(self, keyword: str = "") -> list[dict[str, Any]]:
        """获取新学工系统全部服务目录，支持按关键字（如'请假'）过滤。"""
        self._ensure_xgxt_session()
        res = self.cas.get_json("https://bkxgxt.hzau.edu.cn/zftal-xgxt-web/fwgl/client/myAllFwList.zf")
        items = res.get("myAllFwList") or []
        if keyword:
            items = [item for item in items if keyword in (item.get("fwmc") or "")]
        return items

    def get_xgxt_service_detail(self, service_id: str) -> dict[str, Any]:
        """查询指定学工服务详情（如请假开放时间、办理路由）。"""
        self._ensure_xgxt_session()
        return self.cas.get_json(
            "https://bkxgxt.hzau.edu.cn/zftal-xgxt-web/fwgl/client/details.zf",
            params={"id": service_id},
        )

    def get_xgxt_my_applications(
        self,
        flow_status: str = "underway,back,wait",
        page: int = 1,
        show_count: int = 10,
    ) -> dict[str, Any]:
        """查询新学工系统个人申请记录（包含请假/销假进度）。"""
        self._ensure_xgxt_session()
        return self.cas.get_json(
            "https://bkxgxt.hzau.edu.cn/zftal-xgxt-web/bizFlow/applylist.zf",
            params={"showCount": show_count, "currentPage": page, "flowStatus": flow_status},
        )

    # ---- 3. 网费（zizhu.hzau.edu.cn） ----
    def get_network_overview(self) -> dict[str, Any]:
        """通过 CAS SSO 访问网络自助服务，解析账户概况表格。"""
        self._ensure_logged_in()
        final_url, html = self.cas.get_text("https://zizhu.hzau.edu.cn/sso/ids")
        if "/home" not in final_url:
            final_url, html = self.cas.get_text("https://zizhu.hzau.edu.cn/home")
        return {
            "url": final_url,
            "tables": parse_html_tables(html),
            "html_length": len(html),
        }

    # ---- 4. 财务办公/学费（cwsppt.hzau.edu.cn） ----
    def get_finance_overview(self) -> dict[str, Any]:
        """通过 CAS SSO 访问财务办公系统首页，提取基本信息表格。"""
        self._ensure_logged_in()
        final_url, html = self.cas.get_text("https://cwsppt.hzau.edu.cn/dlpt/caslogin.aspx")
        return {
            "url": final_url,
            "tables": parse_html_tables(html),
            "html_length": len(html),
        }

    # ---- 5. 校园维修（bx.hzau.edu.cn） ----
    def get_repair_campus_list(self) -> Any:
        """通过 CAS SSO 访问校园维修并查询校区字典。"""
        self._ensure_logged_in()
        self.cas.get_text("https://bx.hzau.edu.cn/appcasRepaire/sso/login.jsp")
        ts = int(time.time() * 1000)
        return self.cas.post_json(f"https://bx.hzau.edu.cn/appor/baseset/campus/getCampus?t={ts}&type=houqin")
