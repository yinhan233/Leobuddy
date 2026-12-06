from __future__ import annotations

from typing import Any
from urllib.parse import urlsplit
from urllib.request import getproxies, proxy_bypass

import httpx

from app.core.config import DEEPSEEK_BASE_URL, DEEPSEEK_MODELS, settings


def is_deepseek_api(base_url: str) -> bool:
    return base_url.rstrip("/") in (DEEPSEEK_BASE_URL, f"{DEEPSEEK_BASE_URL}/v1")


def guest_deepseek_config(base_url: str | None, model: str, api_key: str) -> tuple[str, str, str]:
    if base_url is not None and not is_deepseek_api(base_url.strip()):
        raise ValueError("演示模式使用 DeepSeek 官方 API。")
    if model not in DEEPSEEK_MODELS:
        raise ValueError("请选择 DeepSeek 的 Flash 或 V4 Pro 模型。")
    if not 6 <= len(api_key) <= 256 or not api_key.isascii() or not api_key.isprintable():
        raise ValueError("请输入有效的 DeepSeek API Key。")
    return DEEPSEEK_BASE_URL, model, api_key


def _model_transport(url: str) -> httpx.AsyncHTTPTransport:
    target = urlsplit(url)
    proxies = getproxies()
    proxy = proxies.get(target.scheme) or proxies.get("all")
    if proxy and not proxy_bypass(target.netloc):
        if "://" not in proxy:
            proxy = f"http://{proxy}"
        return httpx.AsyncHTTPTransport(proxy=proxy)
    # An explicit transport still reads the system CA configuration. It avoids
    # building httpx URL patterns from unrelated NO_PROXY entries (e.g. ::1/128).
    return httpx.AsyncHTTPTransport()


async def call_chat_completion(
    base_url: str,
    api_key: str,
    model_name: str,
    messages: list[dict[str, Any]],
    tools: list[dict[str, Any]] | None = None,
    *,
    timeout: float | None = None,
    max_tokens: int | None = None,
) -> dict[str, Any]:
    payload: dict[str, Any] = {"model": model_name, "messages": messages, "temperature": 0.2}
    if tools:
        payload["tools"] = tools
    if max_tokens is not None:
        payload["max_tokens"] = max_tokens
    if is_deepseek_api(base_url) and model_name in DEEPSEEK_MODELS:
        payload["thinking"] = {"type": "disabled"}
    url = base_url.rstrip("/") + "/chat/completions"
    async with httpx.AsyncClient(
        timeout=timeout or settings.llm_timeout_seconds,
        transport=_model_transport(url),
    ) as client:
        response = await client.post(
            url,
            headers={"Authorization": f"Bearer {api_key}"},
            json=payload,
        )
        response.raise_for_status()
        return response.json()


def model_error_message(status: int) -> str:
    return {
        401: "API Key 无效或未授权。",
        402: "模型账户余额不足。",
        404: "模型或 API 地址不可用。",
        429: "模型请求过于频繁，请稍后重试。",
    }.get(status, "模型服务暂不可用，请稍后重试。")
