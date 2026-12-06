from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials
from sqlalchemy.orm import Session

from app.core.cache import hzau_session_cache, hzau_user_sessions
from app.core.security import (
    bearer_scheme, create_access_token, decode_access_token, get_current_user,
    hash_password, revoke_access_token, verify_password,
)
from app.db.database import get_db
from app.db.models import KBDocument, Memory, User
from app.db.seed import ensure_demo_user
from app.schemas.dto import AuthTokenResponse, DemoLoginRequest, LoginRequest, UserProfileResponse

router = APIRouter(prefix="/api/auth", tags=["Auth"])


def _build_profile(user: User, db: Session) -> UserProfileResponse:
    mem_cnt = db.query(Memory).filter(Memory.user_id == user.user_id).count()
    doc_cnt = db.query(KBDocument).filter(KBDocument.user_id == user.user_id).count()
    return UserProfileResponse(
        user_id=user.user_id,
        student_no=user.student_no.removeprefix("demo:") if user.is_demo else user.student_no,
        username=user.username,
        college=user.college,
        major_grade=user.major_grade,
        is_demo=user.is_demo,
        memory_count=mem_cnt,
        document_count=doc_cnt,
    )


@router.post("/login", response_model=AuthTokenResponse)
def login(req: LoginRequest, db: Session = Depends(get_db)) -> AuthTokenResponse:
    if req.student_no.startswith("demo:"):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="请选择演示模式")
    user = db.query(User).filter(User.student_no == req.student_no).first()
    if not user:
        # 首次学号登录自动建档（便捷开发与黑客松体验）
        user = User(
            student_no=req.student_no,
            username=f"华农学子_{req.student_no[-4:]}",
            password_hash=hash_password(req.password),
            college="华中农业大学",
            is_demo=False,
        )
        db.add(user)
        db.commit()
        db.refresh(user)
    elif user.is_demo or not verify_password(req.password, user.password_hash):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="学号或密码错误")

    token = create_access_token(user.user_id, user.student_no)
    return AuthTokenResponse(access_token=token, user=_build_profile(user, db))


@router.post("/demo-login", response_model=AuthTokenResponse)
def demo_login(req: DemoLoginRequest = DemoLoginRequest(), db: Session = Depends(get_db)) -> AuthTokenResponse:
    user = ensure_demo_user(db, preset_role=req.preset_role)
    token = create_access_token(user.user_id, user.student_no)
    return AuthTokenResponse(access_token=token, user=_build_profile(user, db))


@router.get("/me", response_model=UserProfileResponse)
def get_me(user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> UserProfileResponse:
    return _build_profile(user, db)


@router.post("/logout")
def logout(
    user: User = Depends(get_current_user),
    credentials: HTTPAuthorizationCredentials = Depends(bearer_scheme),
) -> dict[str, bool]:
    payload = decode_access_token(credentials.credentials)
    session_id = payload.get("hzau_session_id")
    if session_id:
        hzau_session_cache.delete(session_id)
        if hzau_user_sessions.get(str(user.user_id)) == session_id:
            hzau_user_sessions.delete(str(user.user_id))
    revoke_access_token(credentials.credentials, payload)
    return {"logged_out": True}
