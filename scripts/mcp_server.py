"""启动 Leobuddy MCP stdio 服务端入口脚本。"""

from __future__ import annotations

from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "src"))

from leobuddy.mcp_server import main  # noqa: E402

if __name__ == "__main__":
    raise SystemExit(main())
