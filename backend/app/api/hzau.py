from __future__ import annotations

import asyncio
from typing import Any

from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, UploadFile
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.api.auth import _build_profile
from app.core.config import settings
from app.core.security import create_access_token, get_current_user, get_optional_user
from app.db.database import get_db
from app.db.models import CampusSubscription, Course, User
from app.mcp_client.bridge import mcp_bridge
from app.schemas.dto import (
    CampusRunSummaryResponse,
    HzauEmptyRoomsResponse,
    HzauExamsResponse,
    HzauGradesResponse,
    HzauLoginInitResponse,
    HzauLoginSyncRequest,
)
from app.services.hzau.campus_run import campus_run_provider
from app.services.hzau.extensions import query_dorm_power, search_library
from app.services.hzau.normalizer import normalize_health_payload, normalize_network_payload
from app.services.hzau.client import (
    PortalLoginRejected,
    PortalSessionExpired,
    bind_portal_session,
    init_portal_login,
    login_portal_and_sync,
    parse_ics_to_courses,
    portal_session_id,
    query_empty_rooms,
    query_exams,
    query_grades,
    refresh_portal_captcha,
)
from app.services.hzau.schedule_sync import write_synced_courses
from app.services.hzau.private_services import (
    CampusAppNotConnected, campus_app_sms, connect_campus_app, query_bound_dorm_power,
    query_portal_service, query_southlake,
)

router = APIRouter(prefix="/api/hzau", tags=["HZAU Campus Services"])


class CampusAppLoginRequest(BaseModel):
    password: str = Field(min_length=1, max_length=128)


class CampusAppCodeRequest(BaseModel):
    code: str = Field(min_length=1, max_length=12)


@router.get("/login-init", response_model=HzauLoginInitResponse)
async def hzau_login_init() -> HzauLoginInitResponse:
    try:
        res = await init_portal_login()
        return HzauLoginInitResponse(**res)
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"连接华农统一身份认证失败: {exc}") from exc


@router.get("/captcha")
async def hzau_captcha(session_id: str = Query(..., min_length=4)) -> dict[str, str]:
    try:
        img_b64 = await refresh_portal_captcha(session_id)
        return {"captcha_image_b64": img_b64}
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"刷新验证码失败: {exc}") from exc


@router.post("/login-sync")
async def hzau_login_sync(
    req: HzauLoginSyncRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    if user.is_demo or user.student_no != req.username.strip():
        raise HTTPException(status_code=403, detail="请使用与当前账号一致的校园学号登录。")
    res = await _authenticate_portal(req)
    return _open_portal_workspace(db, req.username.strip(), res, replace=req.replace_existing)


async def _authenticate_portal(req: HzauLoginSyncRequest) -> dict[str, Any]:
    try:
        return await login_portal_and_sync(
            username=req.username.strip(),
            password=req.password,
            session_id=req.session_id,
            captcha=req.captcha,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except PortalLoginRejected as exc:
        raise HTTPException(status_code=401, detail={"message": str(exc), "captcha_required": exc.captcha_required}) from exc
    except Exception as exc:
        raise HTTPException(status_code=502, detail="暂时无法连接华农统一身份认证，请检查校园网络后重试。") from exc


def _open_portal_workspace(
    db: Session, student_no: str, result: dict[str, Any], *, replace: bool = True,
) -> dict[str, Any]:
    user = db.query(User).filter(User.student_no == student_no).first()
    if user and user.is_demo:
        user.student_no = f"demo:{student_no}"
        db.flush()
        user = None
    if user is None:
        user = User(student_no=student_no, username=student_no, password_hash="", is_demo=False)
        db.add(user)
    user.password_hash = ""
    user.username = (result.get("user_name") or user.username)[:50]
    user.college = (result.get("college") or user.college or "华中农业大学")[:64]
    major = result.get("major") or user.major_grade
    user.major_grade = major[:64] if major else None
    db.flush()
    write_synced_courses(db, user.user_id, result, replace=replace)
    db.commit()
    session_id = result["session_id"]
    bind_portal_session(user.user_id, session_id)
    return {
        "access_token": create_access_token(user.user_id, user.student_no, session_id),
        "user": _build_profile(user, db),
        "session_id": session_id,
        "hzau_session_id": session_id,
        "user_name": user.username,
        "org_name": result.get("org_name"),
        "week_range": result.get("week_range"),
        "raw_event_count": result.get("raw_event_count", 0),
        "synced_courses": len(result["courses"]),
        "source": result["source"],
        "sync_error": result.get("sync_error"),
        "courses": [c.model_dump() for c in result["courses"]],
    }


@router.post("/portal-login")
async def hzau_portal_login(req: HzauLoginSyncRequest, db: Session = Depends(get_db)) -> dict[str, Any]:
    student_no = req.username.strip()
    if not student_no or len(student_no) > 20 or student_no.startswith("demo:"):
        raise HTTPException(status_code=400, detail="请输入有效的校园学号。")
    if not req.session_id:
        raise HTTPException(status_code=400, detail="请先初始化统一身份认证。")
    result = await _authenticate_portal(req)
    return _open_portal_workspace(db, student_no, result)


@router.post("/env-login-sync")
async def hzau_env_login_sync(db: Session = Depends(get_db)) -> dict[str, Any]:
    """使用本地 .env 中配置的真实华农门户账号登录 CAS、签发真实用户 JWT 并同步真实课表。"""
    if not settings.hzau_enable_env_login:
        raise HTTPException(status_code=403, detail="请使用校园账号登录入口。")
    if not settings.hzau_username or not settings.hzau_password:
        raise HTTPException(status_code=400, detail="本地 .env 尚未配置 HZAU_USERNAME / HZAU_PASSWORD")
    req = HzauLoginSyncRequest(username=settings.hzau_username, password=settings.hzau_password)
    result = await _authenticate_portal(req)
    return _open_portal_workspace(db, req.username.strip(), result)


def _academic_query_session(user: User | None, session_id: str, allow_mock: bool) -> tuple[str, bool]:
    if user and not user.is_demo:
        return portal_session_id(user.user_id, session_id), False
    if session_id:
        raise PortalSessionExpired("请先登录校园账号。")
    return "", allow_mock


@router.get("/grades", response_model=HzauGradesResponse)
async def hzau_grades(
    session_id: str = Query(default=""),
    xnm: str = Query(default=""),
    xqm: str = Query(default=""),
    allow_mock: bool = Query(default=settings.hzau_enable_mock_fallback),
    user: User | None = Depends(get_optional_user),
) -> HzauGradesResponse:
    try:
        session_id, allow_mock = _academic_query_session(user, session_id, allow_mock)
        return await query_grades(session_id=session_id, xnm=xnm, xqm=xqm, allow_mock=allow_mock)
    except PortalSessionExpired as exc:
        raise HTTPException(status_code=401, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"查询成绩失败: {exc}") from exc


@router.get("/exams", response_model=HzauExamsResponse)
async def hzau_exams(
    session_id: str = Query(default=""),
    xnm: str = Query(default=""),
    xqm: str = Query(default=""),
    allow_mock: bool = Query(default=settings.hzau_enable_mock_fallback),
    user: User | None = Depends(get_optional_user),
) -> HzauExamsResponse:
    try:
        session_id, allow_mock = _academic_query_session(user, session_id, allow_mock)
        return await query_exams(session_id=session_id, xnm=xnm, xqm=xqm, allow_mock=allow_mock)
    except PortalSessionExpired as exc:
        raise HTTPException(status_code=401, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"查询考试安排失败: {exc}") from exc


async def _call_stdio_real(tool_name: str, arguments: dict[str, Any] | None = None) -> dict[str, Any]:
    """直调同学封装的真实 MCP stdio 工具（仅用于实时校内接口）。"""
    return await asyncio.to_thread(mcp_bridge._stdio_client.call_tool_sync, tool_name, arguments or {})


def _personal_query_error(exc: Exception, message: str) -> HTTPException:
    if isinstance(exc, PortalSessionExpired):
        return HTTPException(status_code=401, detail=str(exc))
    if isinstance(exc, CampusAppNotConnected):
        return HTTPException(status_code=409, detail=str(exc))
    if isinstance(exc, ValueError):
        return HTTPException(status_code=400, detail=str(exc))
    return HTTPException(status_code=502, detail=message)


@router.get("/empty-rooms")
async def hzau_empty_rooms(
    session_id: str = Query(default=""),
    day_of_week: int = Query(default=1, ge=1, le=7),
    section: str = Query(default="9-10"),
    building: str = Query(default=""),
    site_name: str = Query(default=""),
    date_str: str = Query(default=""),
    allow_mock: bool = Query(default=settings.hzau_enable_mock_fallback),
    user: User | None = Depends(get_optional_user),
) -> Any:
    # 优先调用同学免登录实时空教室矩阵接口（如 site_name="三教A2"）
    if site_name or not session_id:
        try:
            target_site = site_name or (f"{building}1" if building else "三教A1")
            args: dict[str, Any] = {"site_name": target_site}
            if date_str:
                args["date_str"] = date_str
            real_res = await _call_stdio_real("campus_free_rooms", args)
            return {"source": "HZAU_REAL_FREE_ROOMS", **real_res}
        except Exception as exc:
            if not session_id and not allow_mock:
                raise HTTPException(status_code=502, detail="暂时无法连接校园空教室服务，请检查校园网络后重试。") from exc
    try:
        if session_id:
            session_id, allow_mock = _academic_query_session(user, session_id, allow_mock)
        return await query_empty_rooms(
            session_id=session_id,
            day_of_week=day_of_week,
            section=section,
            building=building,
            allow_mock=allow_mock,
        )
    except RuntimeError as exc:
        raise HTTPException(status_code=401, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"查询空闲教室失败: {exc}") from exc


@router.get("/southlake-run")
async def hzau_southlake_run(
    user: User = Depends(get_current_user),
) -> dict[str, Any]:
    """独立通道一：南湖跑（狮山有你应用后端真实接口，与健康云严格分开）。"""
    try:
        data = await query_southlake(user)
        return {"source": "HZAU_SOUTHLAKE_APP", "channel": "southlake_run", "data": data}
    except Exception as exc:
        raise _personal_query_error(exc, "暂时无法查询南湖跑，请检查校园网络或重新连接狮山有你。") from exc


@router.post("/southlake-run/connect")
async def hzau_connect_campus_app(req: CampusAppLoginRequest, user: User = Depends(get_current_user)) -> dict[str, Any]:
    try:
        return await connect_campus_app(user, req.password)
    except Exception as exc:
        raise _personal_query_error(exc, "狮山有你登录失败，请核对密码或检查校园网络。") from exc


@router.post("/southlake-run/send-code")
async def hzau_send_campus_app_code(user: User = Depends(get_current_user)) -> dict[str, Any]:
    try:
        return await campus_app_sms(user)
    except Exception as exc:
        raise _personal_query_error(exc, "短信发送失败，请稍后重试。") from exc


@router.post("/southlake-run/verify-code")
async def hzau_verify_campus_app_code(req: CampusAppCodeRequest, user: User = Depends(get_current_user)) -> dict[str, Any]:
    if not req.code.strip():
        raise HTTPException(status_code=400, detail="请输入短信验证码。")
    try:
        return await campus_app_sms(user, req.code.strip())
    except Exception as exc:
        raise _personal_query_error(exc, "验证失败，请核对短信验证码。") from exc


@router.get("/health/{metric}")
async def hzau_health_cloud(
    metric: str,
    year: str = Query(default=""),
    user: User = Depends(get_current_user),
) -> dict[str, Any]:
    """
    独立通道二：华农门户健康云（CAS 登录态，与南湖跑严格分开）。
    metric 可选：test-scores（体测成绩）、pe-scores（体育成绩）、lake-run（健康云环湖跑）、test-orders（体测预约）。
    """
    tool_map = {
        "test-scores": "campus_health_test_scores",
        "pe-scores": "campus_health_pe_scores",
        "lake-run": "campus_health_lake_run",
        "test-orders": "campus_health_test_orders",
    }
    tool_name = tool_map.get(metric)
    if not tool_name:
        raise HTTPException(status_code=400, detail=f"不支持的健康云指标: {metric}，可选: {', '.join(tool_map.keys())}")
    args = {"year": year} if (metric == "test-scores" and year) else {}
    try:
        data = await query_portal_service(tool_name, user, **args)
        return {
            "source": "HZAU_HEALTH_CLOUD",
            "channel": "health_cloud",
            "metric": metric,
            "summary": normalize_health_payload(metric, data),
            "data": data,
        }
    except Exception as exc:
        raise _personal_query_error(exc, "暂时无法查询健康云，请稍后重试。") from exc


@router.get("/campus-run", response_model=CampusRunSummaryResponse)
async def hzau_campus_run(
    semester: str = Query(default="2026-2027-1"),
    user: User = Depends(get_current_user),
) -> CampusRunSummaryResponse:
    """兼容旧版演示摘要接口；真实数据请使用独立的 /api/hzau/southlake-run 与 /api/hzau/health/lake-run。"""
    return await campus_run_provider.fetch_summary(student_no=user.student_no, semester=semester)


@router.get("/dorm-power/rooms")
async def hzau_dorm_power_rooms(
    build_name: str = Query(..., min_length=1, description="如 博01栋、博12栋A、荟13栋"),
    floor_name: str = Query(..., min_length=1, description="如 1楼 到 6楼"),
) -> dict[str, Any]:
    """查询指定楼栋与楼层的真实寝室房间代码列表（免登录）。"""
    try:
        data = await _call_stdio_real("campus_dorm_power_rooms", {"build_name": build_name, "floor_name": floor_name})
        return {"source": "HZAU_REAL_DORM_ROOMS", **data}
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"获取真实寝室列表失败: {exc}") from exc


@router.get("/dorm-power")
async def hzau_dorm_power(
    room_code: str = Query(default=""),
    building: str = Query(default=""),
    floor: str = Query(default=""),
    room: str = Query(default=""),
    allow_mock: bool = Query(default=False),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Any:
    """
    查询当前用户真实寝室剩余电量：
    - 必须传入 room_code 或 (building + floor + room)，或先通过 PUT /api/hzau/subscriptions/dorm_power 绑定自己寝室；
    - 绝不再伪造默认“荟园6栋312”假数据！
    """
    if not room_code and (not building or not room):
        sub = (
            db.query(CampusSubscription)
            .filter(
                CampusSubscription.user_id == user.user_id,
                CampusSubscription.feature_key == "dorm_power",
                CampusSubscription.enabled.is_(True),
            )
            .first()
        )
        if sub and isinstance(sub.config_json, dict):
            room_code = room_code or str(sub.config_json.get("room_code") or "").strip()
            building = building or str(sub.config_json.get("building") or sub.config_json.get("build_name") or "").strip()
            floor = floor or str(sub.config_json.get("floor") or sub.config_json.get("floor_name") or "").strip()
            room = room or str(sub.config_json.get("room") or sub.config_json.get("room_name") or "").strip()

    if not room_code and not (building and room):
        raise HTTPException(
            status_code=400,
            detail="尚未绑定您的真实寝室信息，请先调用 PUT /api/hzau/subscriptions/dorm_power 绑定楼栋/楼层/房间号，或在参数中传入 build_name/floor_name/room_name。",
        )

    args: dict[str, Any] = {}
    if room_code:
        args["room_code"] = room_code
    else:
        args["build_name"] = building
        if floor:
            args["floor_name"] = floor
        args["room_name"] = room

    try:
        real_data = await query_bound_dorm_power(user, args)
        return {
            "source": "HZAU_REAL_DORM_POWER",
            "building": building,
            "floor": floor,
            "room": room,
            "room_code": room_code,
            "data": real_data,
        }
    except Exception as exc:
        if user.is_demo and allow_mock:
            return await query_dorm_power(building=building, floor=floor or "1楼", room=room, allow_mock=True)
        raise _personal_query_error(exc, "暂时无法查询寝室电量，请检查校园网络。") from exc


@router.get("/library/search")
async def hzau_library_search(
    keyword: str = Query(..., min_length=1),
    search_type: str = Query(default="wrd"),
    page: int = Query(default=1, ge=1),
    allow_mock: bool = Query(default=settings.hzau_enable_mock_fallback),
) -> Any:
    """优先调用同学真实华农图书馆检索接口（免登录），上游异常且允许降级时回退 Mock。"""
    mapped_type = {"title": "wti", "author": "wau", "all": "wrd"}.get(search_type, search_type)
    if mapped_type not in ("wrd", "wti", "wau"):
        mapped_type = "wrd"
    try:
        real_data = await _call_stdio_real(
            "campus_library_search",
            {"keyword": keyword, "search_type": mapped_type, "page": page},
        )
        return {"source": "HZAU_REAL_LIBRARY", "keyword": keyword, "page": page, "data": real_data}
    except Exception as exc:
        if not allow_mock:
            raise HTTPException(status_code=502, detail=f"真实图书馆检索失败: {exc}") from exc
        return await search_library(keyword=keyword, search_type=search_type, page=page, allow_mock=True)


@router.get("/bus/routes")
async def hzau_bus_routes() -> dict[str, Any]:
    try:
        return {"source": "HZAU_REAL_BUS", **(await _call_stdio_real("campus_bus_routes", {}))}
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"获取校巴线路失败: {exc}") from exc


@router.get("/bus/realtime")
async def hzau_bus_realtime() -> dict[str, Any]:
    try:
        return {"source": "HZAU_REAL_BUS", **(await _call_stdio_real("campus_bus_realtime", {}))}
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"获取实时校巴位置失败: {exc}") from exc


@router.get("/chargers")
async def hzau_chargers(group_keyword: str = Query(default="")) -> dict[str, Any]:
    try:
        return {"source": "HZAU_REAL_CHARGER", "data": await _call_stdio_real("campus_charger_status", {"group_keyword": group_keyword})}
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"查询充电桩状态失败: {exc}") from exc


@router.get("/network")
async def hzau_network(user: User = Depends(get_current_user)) -> dict[str, Any]:
    try:
        raw = await query_portal_service("campus_network_overview", user)
        return {
            "source": "HZAU_REAL_NETWORK",
            "summary": normalize_network_payload(raw),
            "data": raw,
        }
    except Exception as exc:
        raise _personal_query_error(exc, "暂时无法查询校园网账户，请稍后重试。") from exc


@router.get("/finance")
async def hzau_finance(user: User = Depends(get_current_user)) -> dict[str, Any]:
    try:
        return {"source": "HZAU_REAL_FINANCE", "data": await query_portal_service("campus_finance_overview", user)}
    except Exception as exc:
        raise _personal_query_error(exc, "暂时无法查询财务概览，请稍后重试。") from exc


@router.get("/payments")
async def hzau_payments() -> dict[str, Any]:
    try:
        return {"source": "HZAU_REAL_PAYMENT", **(await _call_stdio_real("campus_payment_entries", {}))}
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"获取缴费入口失败: {exc}") from exc


@router.get("/leave/services")
async def hzau_leave_services(keyword: str = Query(default="请假"), user: User = Depends(get_current_user)) -> dict[str, Any]:
    try:
        data = await query_portal_service("campus_leave_services", user, keyword=keyword)
        return {"source": "HZAU_REAL_LEAVE", "services": data}
    except Exception as exc:
        raise _personal_query_error(exc, "暂时无法查询学工服务目录，请稍后重试。") from exc


@router.get("/leave/applications")
async def hzau_leave_applications(user: User = Depends(get_current_user)) -> dict[str, Any]:
    try:
        data = await query_portal_service("campus_leave_applications", user)
        return {"source": "HZAU_REAL_LEAVE", "data": data}
    except Exception as exc:
        raise _personal_query_error(exc, "暂时无法查询请假记录，请稍后重试。") from exc


@router.get("/subscriptions")
def list_subscriptions(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    rows = db.query(CampusSubscription).filter(CampusSubscription.user_id == user.user_id).all()
    return {
        "subscriptions": [
            {
                "sub_id": r.sub_id,
                "feature_key": r.feature_key,
                "config": r.config_json,
                "enabled": r.enabled,
            }
            for r in rows
        ]
    }


@router.put("/subscriptions/{feature_key}")
def upsert_subscription(
    feature_key: str,
    payload: dict[str, Any],
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    sub = (
        db.query(CampusSubscription)
        .filter(CampusSubscription.user_id == user.user_id, CampusSubscription.feature_key == feature_key)
        .first()
    )
    if not sub:
        sub = CampusSubscription(
            user_id=user.user_id,
            feature_key=feature_key,
            config_json=payload,
            enabled=True,
        )
        db.add(sub)
    else:
        sub.config_json = payload
        sub.enabled = True
    db.commit()
    db.refresh(sub)
    return {"sub_id": sub.sub_id, "feature_key": sub.feature_key, "config": sub.config_json, "enabled": sub.enabled}


@router.post("/import-ics")
async def hzau_import_ics(
    file: UploadFile = File(...),
    replace_existing: bool = Form(default=True),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    raw_bytes = await file.read()
    try:
        ics_text = raw_bytes.decode("utf-8")
    except UnicodeDecodeError:
        ics_text = raw_bytes.decode("gbk", errors="ignore")

    courses = parse_ics_to_courses(ics_text)
    if not courses:
        raise HTTPException(status_code=400, detail="未能从 .ics 文件中解析出有效课程事件")

    if replace_existing:
        db.query(Course).filter(Course.user_id == user.user_id).delete()
    for c in courses:
        db.add(
            Course(
                user_id=user.user_id,
                course_name=c.name,
                teacher=c.instructor,
                location=c.location,
                day_of_week=c.day_of_week,
                section_start=c.section_start,
                section_end=c.section_end,
            )
        )
    db.commit()
    return {"synced_courses": len(courses), "courses": [c.model_dump() for c in courses]}
