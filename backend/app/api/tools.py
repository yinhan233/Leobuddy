from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.core.security import get_current_user
from app.db.database import get_db
from app.db.models import User
from app.mcp_client.bridge import mcp_bridge
from app.schemas.dto import ToolInvokeRequest, ToolInvokeResponse

router = APIRouter(prefix="/api/tools", tags=["Universal AI Tool Interface"])


@router.get("/status")
def get_tools_status() -> dict[str, Any]:
    """返回当前 MCP 桥接传输模式、外部服务端连接状态及合并后的总工具数。"""
    return mcp_bridge.get_status()


@router.get("/schemas")
def get_tool_schemas() -> dict[str, Any]:
    """
    返回标准 OpenAI Function Calling / JSON Schema 工具清单。
    任意外部 AI / Agent 框架均可直接读取该接口并自动接入华农校园能力。
    """
    tools = mcp_bridge.list_tools()
    return {"count": len(tools), "tools": tools}


@router.post("/invoke", response_model=ToolInvokeResponse)
async def invoke_tool(
    req: ToolInvokeRequest,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ToolInvokeResponse:
    """统一工具执行入口：供任意外部 AI / Agent 按工具名与 JSON 参数直接调用。"""
    try:
        result = await mcp_bridge.call_tool(
            tool_name=req.tool_name,
            arguments=req.arguments,
            user=user,
            db=db,
        )
        return ToolInvokeResponse(tool_name=req.tool_name, ok=True, result=result)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except Exception as exc:
        raise HTTPException(status_code=500, detail=f"工具执行失败: {exc}") from exc
