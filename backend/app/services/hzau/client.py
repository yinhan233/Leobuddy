from __future__ import annotations

import asyncio
import base64
import json
import re
import ssl
import urllib.parse
import uuid
from datetime import datetime, timedelta
from typing import Any

import httpx
from bs4 import BeautifulSoup
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import padding

from app.core.cache import hzau_session_cache
from app.core.config import settings
from app.schemas.dto import (
    HzauCourseDTO,
    HzauEmptyRoomDTO,
    HzauEmptyRoomsResponse,
    HzauExamDTO,
    HzauExamsResponse,
    HzauGradeDTO,
    HzauGradesResponse,
)
from app.services.hzau.mock_data import MOCK_COURSES, MOCK_EMPTY_ROOMS, MOCK_EXAMS, MOCK_GRADES

CAS_BASE = "https://cas-paas.hzau.edu.cn/cas"
PORTAL_URL = "https://portal-paas.hzau.edu.cn/"
PORTAL_API = "https://portal-service.hzau.edu.cn/"
BYJXYT_BASE = "http://byjxyt.hzau.edu.cn"

USER_AGENT = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
    "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
)

DEFAULT_SECTION_START: dict[int, str] = {
    1: "08:00", 2: "09:00", 3: "10:10", 4: "11:10",
    5: "14:00", 6: "15:00", 7: "16:10", 8: "17:10",
    9: "19:00", 10: "20:00", 11: "21:00", 12: "21:55",
}
DEFAULT_SECTION_END: dict[int, str] = {
    1: "08:50", 2: "09:50", 3: "11:00", 4: "12:00",
    5: "14:50", 6: "15:50", 7: "17:00", 8: "18:00",
    9: "19:50", 10: "20:50", 11: "21:50", 12: "22:45",
}


def _build_ssl_context() -> ssl.SSLContext:
    ctx = ssl.create_default_context()
    try:
        ctx.set_ciphers("DEFAULT@SECLEVEL=1")
    except Exception:
        pass
    ctx.options |= getattr(ssl, "OP_LEGACY_SERVER_CONNECT", 0)
    return ctx


async def _req_retry(
    client: httpx.AsyncClient,
    method: str,
    url: str,
    retries: int = 3,
    **kwargs: Any,
) -> httpx.Response:
    for attempt in range(retries):
        try:
            return await client.request(method, url, **kwargs)
        except (httpx.ConnectError, httpx.ReadTimeout):
            if attempt == retries - 1:
                raise
            await asyncio.sleep(0.45 * (attempt + 1))
    raise RuntimeError("Request retries exhausted")


def _rsa_encrypt_pkcs1v15(pem_text: str, plaintext: str) -> str:
    clean = pem_text.strip().strip('"').replace("\\n", "\n")
    if "BEGIN PUBLIC KEY" not in clean:
        clean = f"-----BEGIN PUBLIC KEY-----\n{clean}\n-----END PUBLIC KEY-----"
    pub_key = serialization.load_pem_public_key(clean.encode("utf-8"))
    encrypted = pub_key.encrypt(plaintext.encode("utf-8"), padding.PKCS1v15())
    return "__RSA__" + base64.b64encode(encrypted).decode("ascii")


def _decode_jwt_payload(token: str) -> dict[str, Any]:
    clean = urllib.parse.unquote(token)
    parts = clean.split(".")
    if len(parts) < 2:
        return {}
    seg = parts[1]
    seg += "=" * ((4 - len(seg) % 4) % 4)
    raw = base64.urlsafe_b64decode(seg.encode("ascii"))
    return json.loads(raw.decode("utf-8"))


def _extract_ticket_from_urls(urls: list[str]) -> str | None:
    for u in urls:
        m = re.search(r"[?&]ticket=([^&#]+)", u)
        if m:
            return urllib.parse.unquote(m.group(1))
    return None


def _monday_sunday_range(ref: datetime | None = None) -> tuple[str, str]:
    now = ref or datetime.now()
    monday = now - timedelta(days=now.weekday())
    sunday = monday + timedelta(days=6)
    return monday.strftime("%Y-%m-%d"), sunday.strftime("%Y-%m-%d")


def _current_default_term() -> tuple[str, str]:
    now = datetime.now()
    xnm = str(now.year if now.month >= 8 else now.year - 1)
    xqm = "3" if now.month >= 8 or now.month == 1 else "12"
    return xnm, xqm


def _make_client(cookies: dict[str, str] | None = None) -> httpx.AsyncClient:
    return httpx.AsyncClient(
        headers={"User-Agent": USER_AGENT},
        cookies=cookies or {},
        follow_redirects=True,
        timeout=settings.hzau_request_timeout,
        verify=_build_ssl_context(),
        trust_env=False,
    )


async def init_portal_login() -> dict[str, Any]:
    """预加载华农统一身份认证（cas-paas）会话参数与可选图形验证码。"""
    session_id = uuid.uuid4().hex[:12]
    async with _make_client() as client:
        login_resp = await _req_retry(client, "GET", f"{CAS_BASE}/login", params={"service": PORTAL_URL})
        login_resp.raise_for_status()
        html = login_resp.text

        soup = BeautifulSoup(html, "html.parser")
        exec_input = soup.find("input", {"name": "execution"})
        execution = exec_input["value"] if exec_input and exec_input.get("value") else ""

        pk_resp = await _req_retry(client, "GET", f"{CAS_BASE}/jwt/publicKey")
        pk_resp.raise_for_status()
        public_key = pk_resp.text

        captcha_show = bool(re.search(r"var\s+casServerCaptchaShow\s*=\s*true", html, re.I))
        captcha_b64 = None
        if captcha_show:
            cap_resp = await _req_retry(client, "GET", f"{CAS_BASE}/captcha.jpg")
            if cap_resp.status_code == 200 and cap_resp.content:
                captcha_b64 = base64.b64encode(cap_resp.content).decode("ascii")

        hzau_session_cache.set(
            session_id,
            {
                "cookies": dict(client.cookies),
                "execution": execution,
                "public_key": public_key,
                "authenticated": False,
            },
            ttl=600,
        )

    return {
        "session_id": session_id,
        "captcha_required": captcha_show,
        "captcha_image_b64": captcha_b64,
        "portal_target": PORTAL_URL,
    }


async def refresh_portal_captcha(session_id: str) -> str:
    sess = hzau_session_cache.get(session_id)
    if not sess:
        raise ValueError("登录会话已过期，请重新初始化")
    async with _make_client(sess["cookies"]) as client:
        resp = await _req_retry(client, "GET", f"{CAS_BASE}/captcha.jpg")
        resp.raise_for_status()
        sess["cookies"].update(dict(client.cookies))
        hzau_session_cache.set(session_id, sess, ttl=600)
        return base64.b64encode(resp.content).decode("ascii")


def _parse_zfsoft_kb_list(
    kb_json: dict[str, Any],
    sec_start: dict[int, str],
    sec_end: dict[int, str],
) -> tuple[list[HzauCourseDTO], dict[str, str]]:
    xsxx = kb_json.get("xsxx") or {}
    student_info = {
        "name": str(xsxx.get("XM") or "").strip(),
        "major": str(xsxx.get("ZYMC") or xsxx.get("BJMC") or "").strip(),
        "college": str(xsxx.get("JGMC") or "").strip(),
        "term": f"{xsxx.get('XNM', '')}-{xsxx.get('XQMMC', '')}".strip("-"),
    }

    courses: list[HzauCourseDTO] = []
    seen: set[tuple[str, int, str]] = set()
    for item in kb_json.get("kbList") or []:
        name = str(item.get("kcmc") or "").strip()
        if not name:
            continue
        try:
            day = max(1, min(7, int(item.get("xqj") or 1)))
        except ValueError:
            day = 1

        jcs = str(item.get("jcs") or item.get("jcor") or "1-2")
        parts = [int(x) for x in re.findall(r"\d+", jcs)]
        s_idx = max(1, min(12, parts[0] if parts else 1))
        e_idx = max(s_idx, min(12, parts[-1] if parts else s_idx))
        st = sec_start.get(s_idx, DEFAULT_SECTION_START.get(s_idx, "08:00"))
        et = sec_end.get(e_idx, DEFAULT_SECTION_END.get(e_idx, "09:50"))

        dedup_key = (name, day, st)
        if dedup_key in seen:
            continue
        seen.add(dedup_key)

        zcd = str(item.get("zcd") or "1-18周").strip()
        courses.append(
            HzauCourseDTO(
                id=f"hzau-{uuid.uuid4().hex[:6]}",
                name=name,
                day_of_week=day,
                section_start=s_idx,
                section_end=e_idx,
                start_time=st,
                end_time=et,
                location=str(item.get("cdmc") or "华农教室").strip(),
                instructor=str(item.get("xm") or "").strip(),
                week_range=zcd,
                note=f"{zcd} | 第{jcs}节 | 本研一体化平台",
            )
        )
    return courses, student_info


async def _fetch_section_timings(client: httpx.AsyncClient, portal_headers: dict[str, str]) -> tuple[dict[int, str], dict[int, str]]:
    sec_start = dict(DEFAULT_SECTION_START)
    sec_end = dict(DEFAULT_SECTION_END)
    cn_idx = {"一": 1, "二": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9, "十": 10, "十一": 11, "十二": 12}
    try:
        resp = await _req_retry(client, "GET", f"{PORTAL_API}v1/calendar/share/schedule/getSection", headers=portal_headers)
        if resp.status_code == 200:
            sec_list = ((resp.json().get("data") or {}).get("sectionList")) or []
            for row in sec_list:
                s_label = str(row.get("section") or "").strip()
                idx = cn_idx.get(s_label) or (int(s_label) if s_label.isdigit() else None)
                if idx:
                    st = str(row.get("startTime") or "")[:5]
                    et = str(row.get("endTime") or "")[:5]
                    if st:
                        sec_start[idx] = st
                    if et:
                        sec_end[idx] = et
    except Exception:
        pass
    return sec_start, sec_end


async def _ensure_byjxyt_sso(client: httpx.AsyncClient) -> tuple[str, str]:
    fallback_xnm, fallback_xqm = _current_default_term()
    home_resp = await _req_retry(client, "GET", f"{BYJXYT_BASE}/swlogin")
    if home_resp.status_code != 200 or "byjxyt.hzau.edu.cn" not in str(home_resp.url):
        return fallback_xnm, fallback_xqm
    soup = BeautifulSoup(home_resp.text, "html.parser")
    dqxnm_el = soup.find("input", {"id": "dqxnm"})
    dqxqm_el = soup.find("input", {"id": "dqxqm"})
    xnm = dqxnm_el["value"] if dqxnm_el and dqxnm_el.get("value") else fallback_xnm
    xqm = dqxqm_el["value"] if dqxqm_el and dqxqm_el.get("value") else fallback_xqm
    return xnm, xqm


async def login_portal_and_sync(
    username: str,
    password: str,
    session_id: str = "",
    captcha: str = "",
) -> dict[str, Any]:
    """登录华农 CAS 统一身份认证，缓存短期 Cookie 会话（不落盘密码）并拉取课表。"""
    if not username.strip() or not password:
        raise ValueError("学号和密码不能为空")

    if not session_id or not hzau_session_cache.get(session_id):
        init_res = await init_portal_login()
        session_id = init_res["session_id"]

    sess = hzau_session_cache.get(session_id)
    encoded_pw = _rsa_encrypt_pkcs1v15(sess["public_key"], password)

    async with _make_client(sess["cookies"]) as client:
        form_data = {
            "username": username.strip(),
            "password": encoded_pw,
            "captcha": captcha.strip(),
            "currentMenu": "1",
            "failN": "-1",
            "mfaState": "",
            "execution": sess["execution"],
            "_eventId": "submit",
            "geolocation": "",
            "fpVisitorId": "",
        }
        login_post = await _req_retry(
            client,
            "POST",
            f"{CAS_BASE}/login",
            params={"service": PORTAL_URL},
            data=form_data,
        )
        candidate_urls = [str(r.url) for r in login_post.history] + [str(login_post.url)]
        ticket = _extract_ticket_from_urls(candidate_urls)

        if not ticket:
            soup = BeautifulSoup(login_post.text, "html.parser")
            new_exec = soup.find("input", {"name": "execution"})
            if new_exec and new_exec.get("value"):
                sess["execution"] = new_exec["value"]
            sess["cookies"].update(dict(client.cookies))
            hzau_session_cache.set(session_id, sess, ttl=600)

            err_msg = "统一身份认证失败，请核对学号、密码或验证码。"
            if "验证码" in login_post.text:
                err_msg = "需要输入或刷新图形验证码，请核对后重试。"
            elif "用户名或密码" in login_post.text or "Bad credentials" in login_post.text:
                err_msg = "学号或统一认证密码错误。"
            raise RuntimeError(err_msg)

        claims = _decode_jwt_payload(ticket)
        id_token = str(claims.get("idToken") or ticket)
        portal_headers = {
            "X-Id-Token": id_token,
            "X-Device-Info": "PC",
            "X-Terminal-Info": "PC",
        }

        sec_start, sec_end = await _fetch_section_timings(client, portal_headers)
        xnm, xqm = await _ensure_byjxyt_sso(client)

        courses: list[HzauCourseDTO] = []
        stu_info: dict[str, str] = {}
        for yr, tm in [(xnm, xqm), ("2026", "3"), ("2025", "12")]:
            kb_resp = await _req_retry(
                client,
                "POST",
                f"{BYJXYT_BASE}/kbcx/xskbcx_cxXsKb.html?gnmkdm=N2151",
                data={"xnm": yr, "xqm": tm, "kzlx": "ck", "xsdm": ""},
            )
            if kb_resp.status_code == 200 and "kbList" in kb_resp.text:
                courses, stu_info = _parse_zfsoft_kb_list(kb_resp.json(), sec_start, sec_end)
                if courses:
                    break

        # 保留已认证 Cookie 供后续查询成绩/考试/空闲教室免密使用（TTL 30分钟）
        hzau_session_cache.set(
            session_id,
            {
                "cookies": dict(client.cookies),
                "portal_headers": portal_headers,
                "xnm": xnm,
                "xqm": xqm,
                "authenticated": True,
            },
            ttl=1800,
        )

    start_date, end_date = _monday_sunday_range()
    user_name = stu_info.get("name") or str(claims.get("name") or claims.get("sub") or username.strip())
    org_parts = [p for p in [stu_info.get("college"), stu_info.get("major")] if p]
    return {
        "session_id": session_id,
        "user_name": user_name,
        "org_name": " · ".join(org_parts) if org_parts else "华中农业大学",
        "week_range": f"{start_date} ~ {end_date}",
        "raw_event_count": len(courses),
        "courses": courses,
        "source": "HZAU_BYJXYT",
    }


def _compute_weighted_gpa(grades: list[HzauGradeDTO]) -> tuple[float, float]:
    total_credits = sum(g.credit for g in grades if g.credit > 0)
    if total_credits <= 0:
        return 0.0, 0.0
    weighted = sum(g.credit * g.gpa for g in grades if g.credit > 0) / total_credits
    return round(weighted, 3), round(total_credits, 2)


async def query_grades(
    session_id: str = "",
    xnm: str = "",
    xqm: str = "",
    allow_mock: bool = True,
) -> HzauGradesResponse:
    """查询华农本研一体化平台学生成绩；默认查询全学年历史成绩，未登录或上游受限时可降级至本地 Mock 快照。"""
    sess = hzau_session_cache.get(session_id) if session_id else None
    if sess and sess.get("authenticated"):
        # 当未指定学年学期时传空字符串以查询全部已出分历史成绩
        yr = xnm
        tm = xqm
        try:
            async with _make_client(sess["cookies"]) as client:
                resp = await _req_retry(
                    client,
                    "POST",
                    f"{BYJXYT_BASE}/cjcx/cjcx_cxDgXscj.html?doType=query&gnmkdm=N305005",
                    data={
                        "xnm": yr,
                        "xqm": tm,
                        "_search": "false",
                        "queryModel.showCount": "200",
                        "queryModel.currentPage": "1",
                    },
                )
                if resp.status_code == 200 and "items" in resp.text:
                    items = resp.json().get("items") or []
                    parsed: list[HzauGradeDTO] = []
                    for row in items:
                        try:
                            credit = float(row.get("xf") or 0)
                        except ValueError:
                            credit = 0.0
                        try:
                            gpa = float(row.get("jd") or 0)
                        except ValueError:
                            gpa = 0.0
                        parsed.append(
                            HzauGradeDTO(
                                course_name=str(row.get("kcmc") or "").strip(),
                                credit=credit,
                                score=str(row.get("cj") or "").strip(),
                                gpa=gpa,
                                course_type=str(row.get("kcxzmc") or "").strip(),
                                academic_year=str(row.get("xnmmc") or yr or "全部学年").strip(),
                                semester=str(row.get("xqmmc") or tm or "全部").strip(),
                            )
                        )
                    avg_gpa, total_cr = _compute_weighted_gpa(parsed)
                    return HzauGradesResponse(
                        source="HZAU_BYJXYT",
                        academic_year=yr or "全部学年",
                        semester=tm or "全部",
                        weighted_gpa=avg_gpa,
                        total_credits=total_cr,
                        grades=parsed,
                    )
        except Exception:
            if not allow_mock:
                raise

    if not allow_mock:
        raise RuntimeError("未提供有效的华农认证会话，无法在线查询成绩")

    avg_gpa, total_cr = _compute_weighted_gpa(MOCK_GRADES)
    return HzauGradesResponse(
        source="MOCK_SNAPSHOT",
        academic_year=xnm or "2025-2026",
        semester=xqm or "2",
        weighted_gpa=avg_gpa,
        total_credits=total_cr,
        grades=MOCK_GRADES,
    )


async def query_exams(
    session_id: str = "",
    xnm: str = "",
    xqm: str = "",
    allow_mock: bool = True,
) -> HzauExamsResponse:
    """查询华农本研一体化平台考试安排；未登录或上游受限时可降级至本地 Mock 快照。"""
    sess = hzau_session_cache.get(session_id) if session_id else None
    if sess and sess.get("authenticated"):
        yr = xnm or sess.get("xnm") or _current_default_term()[0]
        tm = xqm or sess.get("xqm") or _current_default_term()[1]
        try:
            async with _make_client(sess["cookies"]) as client:
                resp = await _req_retry(
                    client,
                    "POST",
                    f"{BYJXYT_BASE}/kwgl/kscx_cxXsksxxIndex.html?doType=query&gnmkdm=N358105",
                    data={
                        "xnm": yr,
                        "xqm": tm,
                        "queryModel.showCount": "100",
                        "queryModel.currentPage": "1",
                    },
                )
                if resp.status_code == 200 and "items" in resp.text:
                    items = resp.json().get("items") or []
                    exams = [
                        HzauExamDTO(
                            course_name=str(row.get("kcmc") or "").strip(),
                            exam_time=str(row.get("kssj") or "").strip(),
                            location=str(row.get("cdmc") or "").strip(),
                            seat_no=str(row.get("zwh") or "").strip(),
                            exam_name=str(row.get("ksmc") or "").strip(),
                            exam_mode=str(row.get("ksfs") or "").strip(),
                        )
                        for row in items
                    ]
                    return HzauExamsResponse(
                        source="HZAU_BYJXYT",
                        academic_year=yr,
                        semester=tm,
                        exams=exams,
                    )
        except Exception:
            if not allow_mock:
                raise

    if not allow_mock:
        raise RuntimeError("未提供有效的华农认证会话，无法在线查询考试安排")

    return HzauExamsResponse(
        source="MOCK_SNAPSHOT",
        academic_year=xnm or "2026-2027",
        semester=xqm or "1",
        exams=MOCK_EXAMS,
    )


async def query_empty_rooms(
    session_id: str = "",
    day_of_week: int = 1,
    section: str = "9-10",
    building: str = "",
    allow_mock: bool = True,
) -> HzauEmptyRoomsResponse:
    """查询华农空闲教室（支持按教学楼过滤，未登录或上游异常时可降级至 Mock）。"""
    sess = hzau_session_cache.get(session_id) if session_id else None
    if sess and sess.get("authenticated"):
        yr = sess.get("xnm") or _current_default_term()[0]
        tm = sess.get("xqm") or _current_default_term()[1]
        try:
            async with _make_client(sess["cookies"]) as client:
                resp = await _req_retry(
                    client,
                    "POST",
                    f"{BYJXYT_BASE}/cdjy/cdjy_cxKxcdlb.html?doType=query&gnmkdm=N2155",
                    data={
                        "xnm": yr,
                        "xqm": tm,
                        "xqj": str(day_of_week),
                        "jcd": section,
                        "lh": building,
                        "queryModel.showCount": "50",
                        "queryModel.currentPage": "1",
                    },
                )
                if resp.status_code == 200 and "items" in resp.text:
                    items = resp.json().get("items") or []
                    rooms = [
                        HzauEmptyRoomDTO(
                            room_name=str(row.get("cdmc") or "").strip(),
                            building=str(row.get("lh") or building or "华农教学楼").strip(),
                            room_type=str(row.get("cdlbmc") or "").strip(),
                            seats=int(row.get("zws") or 0),
                        )
                        for row in items
                    ]
                    return HzauEmptyRoomsResponse(
                        source="HZAU_BYJXYT",
                        day_of_week=day_of_week,
                        section=section,
                        rooms=rooms,
                    )
        except Exception:
            if not allow_mock:
                raise

    if not allow_mock:
        raise RuntimeError("未提供有效的华农认证会话，无法在线查询空闲教室")

    filtered = [r for r in MOCK_EMPTY_ROOMS if not building or building in r.building or building in r.room_name]
    return HzauEmptyRoomsResponse(
        source="MOCK_SNAPSHOT",
        day_of_week=day_of_week,
        section=section,
        rooms=filtered,
    )


def parse_ics_to_courses(ics_text: str) -> list[HzauCourseDTO]:
    """解析标准 .ics 日历文件（兼容 WakeUp / 校园日历导出文件）。"""
    events = re.findall(r"BEGIN:VEVENT(.*?)END:VEVENT", ics_text, re.S)
    courses: list[HzauCourseDTO] = []
    seen: set[tuple[str, int, str]] = set()

    for block in events:
        summary_m = re.search(r"SUMMARY[^:]*:(.+)", block)
        dtstart_m = re.search(r"DTSTART[^:]*:(\d{8})T(\d{4})", block)
        dtend_m = re.search(r"DTEND[^:]*:(\d{8})T(\d{4})", block)
        loc_m = re.search(r"LOCATION[^:]*:(.+)", block)
        desc_m = re.search(r"DESCRIPTION[^:]*:(.+)", block)
        if not summary_m or not dtstart_m:
            continue

        title = summary_m.group(1).strip()
        date_obj = datetime.strptime(dtstart_m.group(1), "%Y%m%d")
        weekday = date_obj.isoweekday()
        st = f"{dtstart_m.group(2)[:2]}:{dtstart_m.group(2)[2:4]}"
        et = f"{dtend_m.group(2)[:2]}:{dtend_m.group(2)[2:4]}" if dtend_m else "09:50"
        loc = loc_m.group(1).strip() if loc_m else "华农校园"
        note = desc_m.group(1).strip().replace("\\n", " ")[:80] if desc_m else "ICS 导入"

        if (title, weekday, st) in seen:
            continue
        seen.add((title, weekday, st))

        courses.append(
            HzauCourseDTO(
                id=f"ics-{uuid.uuid4().hex[:6]}",
                name=title,
                day_of_week=weekday,
                section_start=1,
                section_end=2,
                start_time=st,
                end_time=et,
                location=loc,
                note=note,
            )
        )
    return courses


def get_mock_courses() -> list[HzauCourseDTO]:
    return list(MOCK_COURSES)
