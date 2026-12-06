from __future__ import annotations

from pathlib import Path
from pydantic_settings import BaseSettings, SettingsConfigDict

BACKEND_ROOT = Path(__file__).resolve().parents[2]
DATA_DIR = BACKEND_ROOT / "data"
UPLOAD_DIR = BACKEND_ROOT / "uploads"
DEEPSEEK_BASE_URL = "https://api.deepseek.com"
DEEPSEEK_MODEL = "deepseek-flash"
DEEPSEEK_MODELS = (DEEPSEEK_MODEL, "deepseek-v4-pro")


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=str(BACKEND_ROOT / ".env"),
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = "LeoBuddy Backend"
    app_env: str = "development"
    app_host: str = "0.0.0.0"
    app_port: int = 8000
    cors_origins: str = "*"

    jwt_secret_key: str = "leobuddy-dev-secret-key-change-me"
    jwt_expire_minutes: int = 1440

    database_url: str = f"sqlite:///{(DATA_DIR / 'leobuddy.db').as_posix()}"

    # 通用 OpenAI 兼容模型接口配置
    llm_base_url: str = DEEPSEEK_BASE_URL
    llm_api_key: str = ""
    llm_model: str = DEEPSEEK_MODEL
    llm_timeout_seconds: float = 60.0

    # MCP 工具服务桥接配置
    mcp_transport: str = "local"
    mcp_server_url: str = "http://127.0.0.1:8001/mcp"
    mcp_stdio_script: str = "../scripts/mcp_server.py"

    # 华农校园服务配置
    hzau_request_timeout: float = 20.0
    hzau_enable_mock_fallback: bool = True
    hzau_enable_env_login: bool = False
    hzau_username: str = ""
    hzau_password: str = ""

    @property
    def cors_origin_list(self) -> list[str]:
        if self.cors_origins.strip() == "*":
            return ["*"]
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


settings = Settings()
DATA_DIR.mkdir(parents=True, exist_ok=True)
UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
