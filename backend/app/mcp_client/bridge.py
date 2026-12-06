from __future__ import annotations

import asyncio
import json
import os
import subprocess
import sys
import threading
from pathlib import Path
from typing import Any

import httpx
from sqlalchemy.orm import Session

from app.core.config import BACKEND_ROOT, settings
from app.db.models import User
from app.services.hzau.private_services import PORTAL_TOOL_METHODS, query_portal_service
from app.tools.registry import tool_registry

ACCOUNT_TOOL_ALIASES = {
    "campus_scores": "hzau_query_grades",
    "campus_exams": "hzau_query_exams",
    "campus_timetable": "hzau_query_courses",
    "campus_southlake_run": "hzau_query_campus_run",
    "campus_dorm_power_value": "hzau_query_dorm_power",
}
AUTH_TOOLS = {"campus_login_app", "campus_send_sms_code", "campus_submit_sms_code"}


class StdioMCPClient:
    """标准 JSON-RPC 2.0 over stdio MCP 客户端，用于连接同学封装的 scripts/mcp_server.py。"""

    def __init__(self, script_path: Path) -> None:
        self._script_path = script_path
        self._lock = threading.Lock()
        self._proc: subprocess.Popen[str] | None = None
        self._req_id = 0
        self._connected = False
        self._server_info: dict[str, Any] = {}
        self._cached_tools: dict[str, dict[str, Any]] = {}

    def _resolve_script(self) -> Path:
        if self._script_path.is_absolute():
            return self._script_path
        return (BACKEND_ROOT / self._script_path).resolve()

    def _start_locked(self) -> None:
        if self._proc and self._proc.poll() is None and self._connected:
            return
        script = self._resolve_script()
        if not script.exists():
            raise FileNotFoundError(f"未找到 MCP 服务端入口脚本: {script}")

        child_env = os.environ.copy()
        child_env["PYTHONIOENCODING"] = "utf-8"
        # 校园服务 MCP 子进程仅访问 *.hzau.edu.cn，清除代理环境变量以实现校内直连（不影响主进程调 DeepSeek）
        for proxy_key in ("http_proxy", "https_proxy", "all_proxy", "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY"):
            child_env.pop(proxy_key, None)
        child_env["NO_PROXY"] = "*.hzau.edu.cn,hzau.edu.cn,127.0.0.1,localhost"
        child_env["no_proxy"] = "*.hzau.edu.cn,hzau.edu.cn,127.0.0.1,localhost"
        if settings.hzau_username:
            child_env["HZAU_USERNAME"] = settings.hzau_username
        if settings.hzau_password:
            child_env["HZAU_PASSWORD"] = settings.hzau_password

        self._proc = subprocess.Popen(
            [sys.executable, str(script)],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            cwd=str(script.parent.parent),
            env=child_env,
        )
        init_res = self._rpc_locked(
            "initialize",
            {
                "protocolVersion": "2024-11-05",
                "clientInfo": {"name": "leobuddy-backend-host", "version": "1.0.0"},
                "capabilities": {},
            },
        )
        self._server_info = init_res.get("serverInfo") or {}
        list_res = self._rpc_locked("tools/list", {})
        tools = list_res.get("tools") or []
        self._cached_tools = {t["name"]: t for t in tools if isinstance(t, dict) and t.get("name")}
        self._connected = True

    def _rpc_locked(self, method: str, params: dict[str, Any]) -> dict[str, Any]:
        if not self._proc or not self._proc.stdin or not self._proc.stdout:
            raise RuntimeError("MCP stdio 子进程未启动")
        self._req_id += 1
        req = {"jsonrpc": "2.0", "id": self._req_id, "method": method, "params": params}
        self._proc.stdin.write(json.dumps(req, ensure_ascii=False) + "\n")
        self._proc.stdin.flush()

        line = self._proc.stdout.readline()
        if not line:
            self._connected = False
            raise RuntimeError("MCP stdio 服务端意外关闭")
        resp = json.loads(line)
        if "error" in resp:
            raise RuntimeError(str(resp["error"]))
        return resp.get("result") or {}

    def ensure_connected(self) -> bool:
        with self._lock:
            try:
                self._start_locked()
                return self._connected
            except Exception:
                self._connected = False
                return False

    def list_openai_schemas(self) -> list[dict[str, Any]]:
        if not self.ensure_connected():
            return []
        schemas: list[dict[str, Any]] = []
        for name, spec in self._cached_tools.items():
            schemas.append(
                {
                    "type": "function",
                    "function": {
                        "name": name,
                        "description": spec.get("description", ""),
                        "parameters": spec.get("inputSchema") or {"type": "object", "properties": {}},
                    },
                }
            )
        return schemas

    def has_tool(self, tool_name: str) -> bool:
        if not self._connected:
            self.ensure_connected()
        return tool_name in self._cached_tools

    def call_tool_sync(self, tool_name: str, arguments: dict[str, Any]) -> dict[str, Any]:
        with self._lock:
            self._start_locked()
            res = self._rpc_locked("tools/call", {"name": tool_name, "arguments": arguments or {}})
            content = res.get("content") or []
            text_payload = ""
            if content and isinstance(content[0], dict):
                text_payload = str(content[0].get("text") or "")
            parsed: Any
            try:
                parsed = json.loads(text_payload) if text_payload else {}
            except json.JSONDecodeError:
                parsed = {"raw_text": text_payload}

            if res.get("isError"):
                err_msg = parsed.get("error") if isinstance(parsed, dict) else str(parsed)
                raise RuntimeError(err_msg or f"MCP 工具 {tool_name} 执行失败")
            return parsed if isinstance(parsed, dict) else {"data": parsed}

    def status(self) -> dict[str, Any]:
        connected = self.ensure_connected()
        return {
            "connected": connected,
            "server_info": self._server_info if connected else {},
            "tool_count": len(self._cached_tools) if connected else 0,
            "tool_names": list(self._cached_tools.keys()) if connected else [],
        }


class MCPClientBridge:
    """
    统一工具发现与调用桥接器：
    - stdio 模式：连接同学的 scripts/mcp_server.py，并将 27 个实时校园工具与本地 14 个个人效率工具自动合并；
    - http 模式：通过 JSON-RPC 2.0 调用外部 FastMCP HTTP 服务端；
    - local 模式：纯本地 ToolRegistry。
    """

    def __init__(self) -> None:
        self._stdio_client = StdioMCPClient(Path(settings.mcp_stdio_script))

    def list_tools(self, category: str | None = None) -> list[dict[str, Any]]:
        if category is not None or settings.mcp_transport.lower() != "stdio":
            return tool_registry.list_schemas(category=category)

        ext_schemas = self._stdio_client.list_openai_schemas()
        if not ext_schemas:
            # 外部 MCP 未连接时自动回退全部本地工具（含 Mock 兜底）
            return tool_registry.list_schemas()

        # 外部 MCP stdio 已连接时：仅保留本地 personal 工具（记忆/排程/校规RAG/DDL）+ 同学 27 个真实校园工具，消除真假工具重叠
        personal_schemas = tool_registry.list_schemas(category="personal")
        merged = list(personal_schemas)
        seen = {t["function"]["name"] for t in merged}
        for ext in ext_schemas:
            name = ext["function"]["name"]
            if name not in seen and name not in AUTH_TOOLS:
                merged.append(ext)
                seen.add(name)
        return merged

    def get_status(self) -> dict[str, Any]:
        mode = settings.mcp_transport.lower()
        if mode == "stdio":
            ext = self._stdio_client.status()
            local_names = (
                [t["function"]["name"] for t in tool_registry.list_schemas(category="personal")]
                if ext["connected"]
                else tool_registry.list_tool_names()
            )
            merged_count = len(set(local_names) | set(ext["tool_names"]))
            return {
                "transport": "stdio",
                "external_mcp_connected": ext["connected"],
                "external_server": ext["server_info"],
                "external_tool_count": ext["tool_count"],
                "local_tool_count": len(local_names),
                "total_tool_count": merged_count,
                "external_tools": ext["tool_names"],
            }
        local_names = tool_registry.list_tool_names()
        return {
            "transport": mode,
            "external_mcp_connected": False,
            "external_server": {},
            "external_tool_count": 0,
            "local_tool_count": len(local_names),
            "total_tool_count": len(local_names),
            "external_tools": [],
        }

    async def _call_remote_http_mcp(self, tool_name: str, arguments: dict[str, Any]) -> dict[str, Any]:
        payload = {
            "jsonrpc": "2.0",
            "id": 1,
            "method": "tools/call",
            "params": {"name": tool_name, "arguments": arguments},
        }
        async with httpx.AsyncClient(timeout=8.0) as client:
            resp = await client.post(settings.mcp_server_url, json=payload)
            resp.raise_for_status()
            data = resp.json()
            if "error" in data:
                raise RuntimeError(str(data["error"]))
            return data.get("result") or {}

    async def call_tool(
        self,
        tool_name: str,
        arguments: dict[str, Any],
        user: User,
        db: Session,
    ) -> dict[str, Any]:
        if tool_name in AUTH_TOOLS:
            raise ValueError("请在校园查询中连接狮山有你。")
        if tool_name in PORTAL_TOOL_METHODS:
            portal_args = {}
            if tool_name == "campus_health_test_scores":
                portal_args["year"] = str(arguments.get("year", ""))
            elif tool_name == "campus_leave_services":
                portal_args["keyword"] = str(arguments.get("keyword", "请假"))
            data = await query_portal_service(tool_name, user, **portal_args)
            return {"source": "HZAU_CAS", "data": data}
        if tool_name in ACCOUNT_TOOL_ALIASES:
            scoped = dict(arguments)
            if tool_name in {"campus_scores", "campus_exams"}:
                scoped["xnm"] = "" if scoped.get("xnm") == "0" else scoped.get("xnm", "")
                scoped["xqm"] = {"0": "", "1": "3", "2": "12"}.get(scoped.get("xqm"), scoped.get("xqm", ""))
            return await tool_registry.invoke(ACCOUNT_TOOL_ALIASES[tool_name], scoped, user, db)
        if tool_name == "campus_payment_entries":
            arguments = {**arguments, "resolve_network_links": False}

        mode = settings.mcp_transport.lower()
        if mode == "stdio" and self._stdio_client.has_tool(tool_name):
            return await asyncio.to_thread(self._stdio_client.call_tool_sync, tool_name, arguments)

        if mode == "http" and settings.mcp_server_url:
            try:
                remote_args = dict(arguments)
                remote_args.setdefault("user_id", user.user_id)
                return await self._call_remote_http_mcp(tool_name, remote_args)
            except Exception:
                pass

        return await tool_registry.invoke(
            tool_name=tool_name,
            arguments=arguments,
            user=user,
            db=db,
        )


mcp_bridge = MCPClientBridge()
