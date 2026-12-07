#!/usr/bin/env bash
# ==============================================================================
# LeoBuddy（狮搭）一键部署与服务管理脚本
# 适用平台: Linux / macOS / WSL2
# 覆盖模块:
#   1. Backend (FastAPI + LangGraph + SQLite + 内置联调台)
#   2. MCP Server (scripts/mcp_server.py 华农校园工具 stdio 自动桥接)
#   3. Frontend (Flutter Web 编译托管 & Android APK 打包支持)
# ==============================================================================

set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKEND_DIR="${ROOT_DIR}/backend"
FRONTEND_DIR="${ROOT_DIR}/frontend"
STATE_DIR="${ROOT_DIR}/.state/deploy"

BACKEND_PID_FILE="${STATE_DIR}/backend.pid"
FRONTEND_PID_FILE="${STATE_DIR}/frontend.pid"
BACKEND_LOG="${STATE_DIR}/backend.log"
FRONTEND_LOG="${STATE_DIR}/frontend.log"
REQ_HASH_FILE="${STATE_DIR}/requirements.sha256"

APP_HOST="${APP_HOST:-0.0.0.0}"
BACKEND_PORT="${BACKEND_PORT:-8000}"
FRONTEND_PORT="${FRONTEND_PORT:-5173}"
LEOBUDDY_API_URL="${LEOBUDDY_API_URL:-http://127.0.0.1:${BACKEND_PORT}}"
PYPI_MIRROR="${PYPI_MIRROR:-https://pypi.tuna.tsinghua.edu.cn/simple}"

# 颜色输出（非交互终端自动降级纯文本）
if [[ -t 1 ]]; then
  C_GREEN=$'\033[0;32m'
  C_BLUE=$'\033[0;34m'
  C_YELLOW=$'\033[1;33m'
  C_RED=$'\033[0;31m'
  C_BOLD=$'\033[1m'
  C_RESET=$'\033[0m'
else
  C_GREEN='' C_BLUE='' C_YELLOW='' C_RED='' C_BOLD='' C_RESET=''
fi

info()  { printf "${C_BLUE}[INFO]${C_RESET} %s\n" "$*"; }
ok()    { printf "${C_GREEN}[ OK ]${C_RESET} %s\n" "$*"; }
warn()  { printf "${C_YELLOW}[WARN]${C_RESET} %s\n" "$*"; }
err()   { printf "${C_RED}[ERR ]${C_RESET} %s\n" "$*" >&2; }

mkdir -p "${STATE_DIR}"

usage() {
  cat <<EOF
${C_BOLD}LeoBuddy（狮搭）一键部署脚本${C_RESET}

用法:
  ./deploy.sh [命令] [选项]

核心命令:
  up              一键初始化环境、数据库预热并后台启动全部服务（默认命令）
  down | stop     优雅停止所有运行中的前后端服务
  restart         重启所有服务
  status          查看服务运行状态、端口与 MCP 工具桥接健康度
  logs            实时查看后端与前端运行日志 (Ctrl+C 退出)
  test            一键运行 MCP 工具库测试 + 后端 pytest 测试 + Flutter 测试
  build-apk       一键编译 Android Release 安装包 (.apk)

可选参数 (配合 up / restart 使用):
  --force-install 强制重新安装 Python 与 Flutter 依赖
  --rebuild-web   强制重新执行 flutter build web --release
  --docker-web    宿主机未安装 Flutter 时，调用 Docker 镜像编译前端静态产物
  --backend-only  仅部署并启动后端与 MCP 工具服务（跳过 Flutter 前端）

环境变量覆盖示例:
  BACKEND_PORT=8080 FRONTEND_PORT=3000 ./deploy.sh up
EOF
}

# ------------------------------------------------------------------------------
# 工具探测辅助函数
# ------------------------------------------------------------------------------
find_python() {
  if command -v python3 >/dev/null 2>&1; then
    command -v python3
  elif command -v python >/dev/null 2>&1; then
    command -v python
  else
    err "未检测到 Python 3，请先安装 Python 3.10 及以上版本。"
    exit 1
  fi
}

find_flutter() {
  if command -v flutter >/dev/null 2>&1; then
    command -v flutter
    return 0
  fi
  local candidates=(
    "${HOME}/flutter/bin/flutter"
    "${HOME}/fvm/default/bin/flutter"
    "/opt/flutter/bin/flutter"
    "/snap/bin/flutter"
    "${HOME}/development/flutter/bin/flutter"
  )
  for c in "${candidates[@]}"; do
    if [[ -x "${c}" ]]; then
      echo "${c}"
      return 0
    fi
  done
  return 1
}

is_pid_running() {
  local pid_file="$1"
  if [[ -f "${pid_file}" ]]; then
    local pid
    pid="$(cat "${pid_file}" 2>/dev/null || true)"
    if [[ -n "${pid}" ]] && kill -0 "${pid}" 2>/dev/null; then
      return 0
    fi
  fi
  return 1
}

check_port_free() {
  local port="$1"
  local py_bin
  py_bin="$(find_python)"
  "${py_bin}" - "${port}" <<'PY'
import socket, sys
port = int(sys.argv[1])
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
    s.settimeout(0.3)
    in_use = (s.connect_ex(("127.0.0.1", port)) == 0)
sys.exit(1 if in_use else 0)
PY
}

# ------------------------------------------------------------------------------
# 1. 配置文件初始化与安全密钥生成
# ------------------------------------------------------------------------------
ensure_env_files() {
  local py_bin
  py_bin="$(find_python)"

  if [[ ! -f "${ROOT_DIR}/.env" && -f "${ROOT_DIR}/.env.example" ]]; then
    cp "${ROOT_DIR}/.env.example" "${ROOT_DIR}/.env"
    info "已从模板初始化根目录配置文件: .env"
  fi

  if [[ ! -f "${BACKEND_DIR}/.env" && -f "${BACKEND_DIR}/.env.example" ]]; then
    cp "${BACKEND_DIR}/.env.example" "${BACKEND_DIR}/.env"
    info "已从模板初始化后端配置文件: backend/.env"
  fi

  # 自动升级默认不安全的 JWT 密钥、开启 stdio MCP 桥接，并同步根目录 HZAU 凭据
  "${py_bin}" - "${ROOT_DIR}/.env" "${BACKEND_DIR}/.env" "${BACKEND_PORT}" <<'PY'
from pathlib import Path
import secrets
import sys

root_env_path = Path(sys.argv[1])
be_env_path = Path(sys.argv[2])
be_port = sys.argv[3]

def parse_env(p: Path) -> dict[str, str]:
    res = {}
    if not p.exists():
        return res
    for raw in p.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        res[k.strip()] = v.strip()
    return res

root_kv = parse_env(root_env_path)
if be_env_path.exists():
    lines = be_env_path.read_text(encoding="utf-8").splitlines()
    updated = []
    seen_keys = set()
    changed = False
    for line in lines:
        stripped = line.strip()
        if stripped and not stripped.startswith("#") and "=" in stripped:
            k, v = stripped.split("=", 1)
            k = k.strip()
            v = v.strip()
            seen_keys.add(k)
            if k == "JWT_SECRET_KEY" and v in ("", "change-this-secret-key-in-production", "leobuddy-dev-secret-key-change-me"):
                line = f"JWT_SECRET_KEY={secrets.token_hex(32)}"
                changed = True
            elif k == "MCP_TRANSPORT" and v == "local":
                line = "MCP_TRANSPORT=stdio"
                changed = True
            elif k == "APP_PORT" and v != be_port:
                line = f"APP_PORT={be_port}"
                changed = True
        updated.append(line)

    for cred_key in ("HZAU_USERNAME", "HZAU_PASSWORD"):
        if cred_key not in seen_keys and root_kv.get(cred_key):
            updated.append(f"{cred_key}={root_kv[cred_key]}")
            changed = True

    if changed:
        be_env_path.write_text("\n".join(updated) + "\n", encoding="utf-8")
PY
  ok "环境变量与安全配置校验完成 (MCP_TRANSPORT=stdio 已就绪)"
}

# ------------------------------------------------------------------------------
# 2. 后端虚拟环境、依赖安装与数据库/MCP 预热
# ------------------------------------------------------------------------------
setup_backend() {
  local force_install="$1"
  local py_bin
  py_bin="$(find_python)"
  local venv_dir="${BACKEND_DIR}/.venv"
  local venv_py="${venv_dir}/bin/python"

  if [[ ! -x "${venv_py}" ]]; then
    info "正在创建后端 Python 虚拟环境 (${venv_dir})..."
    if command -v uv >/dev/null 2>&1; then
      uv venv "${venv_dir}" --python "${py_bin}"
    else
      "${py_bin}" -m venv "${venv_dir}"
    fi
  fi

  local cur_hash=""
  if command -v sha256sum >/dev/null 2>&1; then
    cur_hash="$(sha256sum "${BACKEND_DIR}/requirements.txt" | awk '{print $1}')"
  elif command -v shasum >/dev/null 2>&1; then
    cur_hash="$(shasum -a 256 "${BACKEND_DIR}/requirements.txt" | awk '{print $1}')"
  fi
  local old_hash=""
  [[ -f "${REQ_HASH_FILE}" ]] && old_hash="$(cat "${REQ_HASH_FILE}" 2>/dev/null || true)"

  if [[ "${force_install}" == "true" || -z "${cur_hash}" || "${cur_hash}" != "${old_hash}" ]] || ! "${venv_py}" -c "import fastapi, uvicorn, sqlalchemy, langgraph" >/dev/null 2>&1; then
    info "正在安装后端 Python 依赖..."
    if command -v uv >/dev/null 2>&1; then
      if ! uv pip install --python "${venv_py}" -r "${BACKEND_DIR}/requirements.txt"; then
        warn "默认源连接较慢，自动切换镜像源重试 (${PYPI_MIRROR})..."
        uv pip install --python "${venv_py}" -i "${PYPI_MIRROR}" -r "${BACKEND_DIR}/requirements.txt"
      fi
    else
      if ! "${venv_py}" -m pip install --upgrade pip -q || ! "${venv_py}" -m pip install -r "${BACKEND_DIR}/requirements.txt"; then
        warn "默认源连接较慢，自动切换镜像源重试 (${PYPI_MIRROR})..."
        "${venv_py}" -m pip install -i "${PYPI_MIRROR}" -r "${BACKEND_DIR}/requirements.txt"
      fi
    fi
    [[ -n "${cur_hash}" ]] && echo "${cur_hash}" > "${REQ_HASH_FILE}"
    ok "后端依赖安装完成"
  else
    ok "后端依赖已是最新，跳过重复安装 (使用 --force-install 可强制重装)"
  fi

  info "正在初始化 SQLite 数据库、预置华农 Demo 数据并校验 MCP 桥接..."
  (
    cd "${BACKEND_DIR}"
    "${venv_py}" - <<'PY'
from app.db.database import SessionLocal, init_db
from app.db.seed import ensure_demo_user
from app.mcp_client.bridge import mcp_bridge

init_db()
with SessionLocal() as db:
    demo = ensure_demo_user(db, "cs_junior_2024")
    sno = demo.student_no

status = mcp_bridge.get_status()
print(
    f"  -> 数据库就绪 | 预置演示学号: {sno} | "
    f"可用 AI 工具总数: {status['total_tool_count']} "
    f"(校园 MCP stdio 连通: {status['external_mcp_connected']})"
)
PY
  )
  ok "数据库与 MCP 工具桥预热完成"
}

# ------------------------------------------------------------------------------
# 3. 前端 Flutter Web 构建
# ------------------------------------------------------------------------------
build_frontend_web() {
  local force_install="$1"
  local rebuild_web="$2"
  local docker_web="$3"
  local web_index="${FRONTEND_DIR}/build/web/index.html"

  if [[ -f "${web_index}" && "${rebuild_web}" != "true" && "${force_install}" != "true" ]]; then
    ok "检测到已编译的 Flutter Web 静态产物 (使用 --rebuild-web 可重新编译)"
    return 0
  fi

  local flutter_bin=""
  if flutter_bin="$(find_flutter)"; then
    info "检测到本机 Flutter SDK (${flutter_bin})，正在构建 Web 端 (API=${LEOBUDDY_API_URL})..."
    (
      cd "${FRONTEND_DIR}"
      "${flutter_bin}" pub get
      "${flutter_bin}" build web --release --dart-define="LEOBUDDY_API_URL=${LEOBUDDY_API_URL}"
    )
    ok "Flutter Web Release 构建完成"
    return 0
  fi

  if [[ "${docker_web}" == "true" ]]; then
    if ! command -v docker >/dev/null 2>&1; then
      err "指定了 --docker-web，但未检测到 docker 命令。"
      return 1
    fi
    info "正在使用 Docker (ghcr.io/cirruslabs/flutter:stable) 容器化构建 Flutter Web..."
    docker run --rm \
      -u "$(id -u):$(id -g)" \
      -e HOME=/tmp \
      -v "${FRONTEND_DIR}:/app" \
      -w /app \
      ghcr.io/cirruslabs/flutter:stable \
      sh -c "flutter pub get && flutter build web --release --dart-define=LEOBUDDY_API_URL=${LEOBUDDY_API_URL}"
    ok "Docker 容器构建 Flutter Web 完成"
    return 0
  fi

  warn "未在本机检测到 Flutter SDK，跳过 Flutter Web 编译（后端内置联调台仍可直接使用）。"
  warn "如需构建 Flutter Web 界面，可安装 Flutter SDK 或执行: ./deploy.sh up --docker-web"
  return 1
}

# ------------------------------------------------------------------------------
# 4. 服务启停控制
# ------------------------------------------------------------------------------
stop_services() {
  local stopped_any=false
  if is_pid_running "${FRONTEND_PID_FILE}"; then
    local fpid
    fpid="$(cat "${FRONTEND_PID_FILE}")"
    info "正在停止前端静态托管服务 (PID: ${fpid})..."
    kill "${fpid}" 2>/dev/null || true
    rm -f "${FRONTEND_PID_FILE}"
    stopped_any=true
  else
    rm -f "${FRONTEND_PID_FILE}"
  fi

  if is_pid_running "${BACKEND_PID_FILE}"; then
    local bpid
    bpid="$(cat "${BACKEND_PID_FILE}")"
    info "正在停止后端与 MCP 宿主服务 (PID: ${bpid})..."
    kill "${bpid}" 2>/dev/null || true
    for _ in {1..10}; do
      kill -0 "${bpid}" 2>/dev/null || break
      sleep 0.3
    done
    kill -9 "${bpid}" 2>/dev/null || true
    rm -f "${BACKEND_PID_FILE}"
    stopped_any=true
  else
    rm -f "${BACKEND_PID_FILE}"
  fi

  if [[ "${stopped_any}" == "true" ]]; then
    ok "所有 LeoBuddy 服务已停止"
  else
    info "当前没有由脚本托管运行中的服务"
  fi
}

start_backend_daemon() {
  if ! check_port_free "${BACKEND_PORT}"; then
    err "后端目标端口 ${BACKEND_PORT} 已被占用！请检查占用进程或通过 BACKEND_PORT=8080 ./deploy.sh up 更换端口。"
    exit 1
  fi

  local venv_py="${BACKEND_DIR}/.venv/bin/python"
  info "正在后台启动 LeoBuddy 后端服务 (监听 ${APP_HOST}:${BACKEND_PORT})..."
  (
    cd "${BACKEND_DIR}"
    nohup "${venv_py}" -m uvicorn app.main:app \
      --host "${APP_HOST}" \
      --port "${BACKEND_PORT}" \
      > "${BACKEND_LOG}" 2>&1 &
    echo $! > "${BACKEND_PID_FILE}"
  )

  # 轮询健康检查接口
  local py_bin
  py_bin="$(find_python)"
  local healthy=false
  for _ in {1..25}; do
    if ! is_pid_running "${BACKEND_PID_FILE}"; then
      break
    fi
    if "${py_bin}" -c "import urllib.request, sys; r = urllib.request.urlopen('http://127.0.0.1:${BACKEND_PORT}/health', timeout=1); sys.exit(0 if r.status == 200 else 1)" >/dev/null 2>&1; then
      healthy=true
      break
    fi
    sleep 0.4
  done

  if [[ "${healthy}" != "true" ]]; then
    err "后端服务启动异常，最近日志如下 (${BACKEND_LOG}):"
    tail -n 30 "${BACKEND_LOG}" >&2 || true
    exit 1
  fi
  ok "后端服务启动成功 (PID: $(cat "${BACKEND_PID_FILE}"))"
}

start_frontend_daemon() {
  local web_dir="${FRONTEND_DIR}/build/web"
  if [[ ! -f "${web_dir}/index.html" ]]; then
    return 0
  fi

  if ! check_port_free "${FRONTEND_PORT}"; then
    err "前端目标端口 ${FRONTEND_PORT} 已被占用！可通过 FRONTEND_PORT=3000 ./deploy.sh up 更换端口。"
    exit 1
  fi

  local py_bin
  py_bin="$(find_python)"
  info "正在后台启动 Flutter Web 静态服务 (监听 ${APP_HOST}:${FRONTEND_PORT})..."
  nohup "${py_bin}" - "${web_dir}" "${APP_HOST}" "${FRONTEND_PORT}" > "${FRONTEND_LOG}" 2>&1 <<'PY' &
import http.server
import mimetypes
import os
import socketserver
import sys

web_dir, host, port = sys.argv[1], sys.argv[2], int(sys.argv[3])
os.chdir(web_dir)
mimetypes.add_type("application/wasm", ".wasm")
mimetypes.add_type("application/javascript", ".js")

class SPAHandler(http.server.SimpleHTTPRequestHandler):
    def send_error(self, code, message=None, explain=None):
        if code == 404 and os.path.exists("index.html"):
            self.path = "/index.html"
            return self.do_GET()
        super().send_error(code, message, explain)

class ThreadingServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True
    allow_reuse_address = True

with ThreadingServer((host, port), SPAHandler) as httpd:
    httpd.serve_forever()
PY
  echo $! > "${FRONTEND_PID_FILE}"
  sleep 0.5
  if is_pid_running "${FRONTEND_PID_FILE}"; then
    ok "Flutter Web 前端服务启动成功 (PID: $(cat "${FRONTEND_PID_FILE}"))"
  else
    warn "前端静态服务未能保持运行，请检查 ${FRONTEND_LOG}"
  fi
}

print_summary() {
  printf "\n${C_BOLD}==============================================================${C_RESET}\n"
  printf "${C_GREEN}${C_BOLD}  LeoBuddy（狮搭）部署运行就绪！${C_RESET}\n"
  printf "${C_BOLD}==============================================================${C_RESET}\n"
  printf "  • 后端内置联调台 : http://127.0.0.1:${BACKEND_PORT}/\n"
  printf "  • OpenAPI 文档   : http://127.0.0.1:${BACKEND_PORT}/docs\n"
  printf "  • 健康检查与工具 : http://127.0.0.1:${BACKEND_PORT}/api/tools/status\n"
  if is_pid_running "${FRONTEND_PID_FILE}"; then
    printf "  • Flutter Web 端 : http://127.0.0.1:${FRONTEND_PORT}/\n"
  fi
  printf "  • 预置体验账号   : 学号 2024317220001 / 密码 demo123456\n"
  printf "${C_BOLD}--------------------------------------------------------------${C_RESET}\n"
  printf "  常用命令: ./deploy.sh status | ./deploy.sh logs | ./deploy.sh down\n"
  printf "${C_BOLD}==============================================================${C_RESET}\n\n"
}

show_status() {
  local py_bin
  py_bin="$(find_python)"
  printf "\n${C_BOLD}=== LeoBuddy 服务状态 ===${C_RESET}\n"
  if is_pid_running "${BACKEND_PID_FILE}"; then
    ok "Backend  运行中 (PID: $(cat "${BACKEND_PID_FILE}"), URL: http://127.0.0.1:${BACKEND_PORT})"
    "${py_bin}" - "${BACKEND_PORT}" <<'PY' || true
import json, sys, urllib.request
port = sys.argv[1]
try:
    with urllib.request.urlopen(f"http://127.0.0.1:{port}/api/tools/status", timeout=2) as r:
        st = json.loads(r.read().decode("utf-8"))
        print(f"       MCP 模式: {st.get('transport')} | 外部MCP连通: {st.get('external_mcp_connected')} | 已注册总工具数: {st.get('total_tool_count')}")
except Exception as e:
    print(f"       工具状态查询提示: {e}")
PY
  else
    warn "Backend  未运行"
  fi

  if is_pid_running "${FRONTEND_PID_FILE}"; then
    ok "Frontend 运行中 (PID: $(cat "${FRONTEND_PID_FILE}"), URL: http://127.0.0.1:${FRONTEND_PORT})"
  else
    warn "Frontend 未运行"
  fi
  echo ""
}

run_all_tests() {
  ensure_env_files
  setup_backend "false"
  local py_bin
  py_bin="$(find_python)"
  local venv_py="${BACKEND_DIR}/.venv/bin/python"

  info "1/3 运行校园 MCP 工具库单元测试 (tests/)..."
  (cd "${ROOT_DIR}" && "${py_bin}" -m unittest discover -s tests -v)
  ok "MCP 工具库单元测试全部通过"

  info "2/3 运行 FastAPI 后端与智能体集成测试 (backend/tests/)..."
  (cd "${BACKEND_DIR}" && "${venv_py}" -m pytest tests/ -v)
  ok "后端集成测试全部通过"

  local flutter_bin=""
  if flutter_bin="$(find_flutter)"; then
    info "3/3 运行 Flutter 客户端组件测试 (frontend/test/)..."
    (cd "${FRONTEND_DIR}" && "${flutter_bin}" test)
    ok "Flutter 客户端测试全部通过"
  else
    warn "3/3 本机未检测到 Flutter SDK，跳过 Flutter Widget 测试"
  fi
}

build_android_apk() {
  local flutter_bin=""
  if ! flutter_bin="$(find_flutter)"; then
    err "未检测到本机 Flutter SDK，无法直接打包 APK，请先配置 Flutter 与 Android SDK。"
    exit 1
  fi
  info "正在编译 LeoBuddy Android Release APK (API=${LEOBUDDY_API_URL})..."
  (
    cd "${FRONTEND_DIR}"
    "${flutter_bin}" pub get
    "${flutter_bin}" build apk --release --dart-define="LEOBUDDY_API_URL=${LEOBUDDY_API_URL}"
  )
  ok "APK 打包完成: ${FRONTEND_DIR}/build/app/outputs/flutter-apk/app-release.apk"
}

# ------------------------------------------------------------------------------
# 主入口参数解析
# ------------------------------------------------------------------------------
ACTION="up"
if [[ $# -gt 0 && "${1}" != --* ]]; then
  ACTION="$1"
  shift
fi

FORCE_INSTALL="false"
REBUILD_WEB="false"
DOCKER_WEB="false"
BACKEND_ONLY="false"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --force-install) FORCE_INSTALL="true" ;;
    --rebuild-web)   REBUILD_WEB="true" ;;
    --docker-web)    DOCKER_WEB="true" ;;
    --backend-only)  BACKEND_ONLY="true" ;;
    -h|--help)       usage; exit 0 ;;
    *)               err "未知参数: $1"; usage; exit 1 ;;
  esac
  shift
done

case "${ACTION}" in
  up|start)
    stop_services
    ensure_env_files
    setup_backend "${FORCE_INSTALL}"
    if [[ "${BACKEND_ONLY}" != "true" ]]; then
      build_frontend_web "${FORCE_INSTALL}" "${REBUILD_WEB}" "${DOCKER_WEB}" || true
    fi
    start_backend_daemon
    if [[ "${BACKEND_ONLY}" != "true" ]]; then
      start_frontend_daemon
    fi
    print_summary
    ;;
  down|stop)
    stop_services
    ;;
  restart)
    stop_services
    ensure_env_files
    setup_backend "${FORCE_INSTALL}"
    if [[ "${BACKEND_ONLY}" != "true" ]]; then
      build_frontend_web "${FORCE_INSTALL}" "${REBUILD_WEB}" "${DOCKER_WEB}" || true
    fi
    start_backend_daemon
    if [[ "${BACKEND_ONLY}" != "true" ]]; then
      start_frontend_daemon
    fi
    print_summary
    ;;
  status)
    show_status
    ;;
  logs)
    info "正在跟踪运行日志 (按 Ctrl+C 退出)..."
    touch "${BACKEND_LOG}" "${FRONTEND_LOG}"
    tail -n 50 -f "${BACKEND_LOG}" "${FRONTEND_LOG}"
    ;;
  test)
    run_all_tests
    ;;
  build-apk)
    build_android_apk
    ;;
  help|-h|--help)
    usage
    ;;
  *)
    err "未知命令: ${ACTION}"
    usage
    exit 1
    ;;
esac
