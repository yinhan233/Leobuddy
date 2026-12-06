from __future__ import annotations

from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse

from app.api import auth, chat, hzau, kb, memories, schedule, settings as llm_settings, tools
from app.core.config import settings
from app.db.database import init_db


@asynccontextmanager
async def lifespan(_: FastAPI):
    init_db()
    yield


app = FastAPI(
    title=settings.app_name,
    version="1.0.0",
    description="LeoBuddy（狮搭）华中农业大学个人校园生活智能体后端服务与通用 AI 工具接口。",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origin_list,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
    expose_headers=["X-Session-Id"],
)

app.include_router(auth.router)
app.include_router(llm_settings.router)
app.include_router(hzau.router)
app.include_router(schedule.router)
app.include_router(memories.router)
app.include_router(kb.router)
app.include_router(chat.router)
app.include_router(tools.router)


CONSOLE_HTML = Path(__file__).resolve().parent / "static" / "console.html"


@app.get("/", include_in_schema=False)
def console_index() -> FileResponse:
    return FileResponse(CONSOLE_HTML)


@app.get("/health", tags=["System"])
def health_check() -> dict[str, str]:
    return {"status": "ok", "service": settings.app_name}
