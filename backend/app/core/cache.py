from __future__ import annotations

import time
from typing import Any


class MemoryTTLCache:
    """轻量级进程内 TTL 缓存，用于短期会话、排程草稿与验证码状态存储。"""

    def __init__(self, default_ttl: int = 300) -> None:
        self._default_ttl = default_ttl
        self._store: dict[str, tuple[float, Any]] = {}

    def _purge(self) -> None:
        now = time.time()
        expired = [k for k, (exp, _) in self._store.items() if exp <= now]
        for k in expired:
            self._store.pop(k, None)

    def set(self, key: str, value: Any, ttl: int | None = None) -> None:
        self._purge()
        expire_at = time.time() + (ttl if ttl is not None else self._default_ttl)
        self._store[key] = (expire_at, value)

    def get(self, key: str, default: Any = None) -> Any:
        self._purge()
        item = self._store.get(key)
        if not item:
            return default
        return item[1]

    def pop(self, key: str, default: Any = None) -> Any:
        self._purge()
        item = self._store.pop(key, None)
        if not item:
            return default
        return item[1]

    def delete(self, key: str) -> None:
        self._store.pop(key, None)


plan_draft_cache = MemoryTTLCache(default_ttl=1800)
hzau_session_cache = MemoryTTLCache(default_ttl=600)
hzau_user_sessions = MemoryTTLCache(default_ttl=1800)
revoked_access_tokens = MemoryTTLCache()
