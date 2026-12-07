<div align="center">

# LeoBuddy · 狮搭

**华中农业大学个人校园生活智能体（Personal Agent）与标准化 MCP 服务平台**

*「7425 亩狮山很大，还好有懂校规、懂课表、更懂你习惯的专属 AI 搭子。」*

[![Python](https://img.shields.io/badge/Python-3.11+-3776AB?logo=python&logoColor=white)](./backend)
[![FastAPI](https://img.shields.io/badge/FastAPI-0.115+-009688?logo=fastapi&logoColor=white)](./backend)
[![LangGraph](https://img.shields.io/badge/Agent-LangGraph%20%2B%20SSE-1C3C3C)](./backend/app/agent)
[![MCP](https://img.shields.io/badge/Protocol-MCP%20JSON--RPC%202.0-7C3AED)](./src/leobuddy/mcp_server.py)
[![Flutter](https://img.shields.io/badge/Flutter-3.24+%20Web%20%7C%20Android%20%7C%20iOS-02569B?logo=flutter&logoColor=white)](./frontend)

[核心特性](#-核心特性) · [系统架构](#-系统架构) · [一键部署](#-快速开始一键部署) · [MCP 独立接入](#-mcp-服务端接入供任意-ai-客户端调用) · [工程文档](#-工程与设计文档)

</div>

---

## 📖 项目简介

**LeoBuddy（狮搭）** 是面向华中农业大学在校生打造的轻量化、本地优先、透明可控的 **Personal Agent**。项目将**校本/私有双层知识库问答**、**华农 1~12 节课表与 DDL 偏好感知排程**、**显隐双通道个人长期记忆库**以及 **27+ 项真实华农校园生活接口（教务、校巴、空教室、电费、南湖跑、健康云等）** 深度融合，同时提供跨平台客户端（Flutter Web / Android / iOS）与标准 MCP 协议工具服务。

---

## ✨ 核心特性

1. **双层校园知识库溯源问答（Dual-Layer RAG）**
   - 内置《华中农业大学本科生手册》、转专业与推免保研细则、选课指南等公共知识语料，支持用户上传个人培养方案（PDF / MD / TXT，内置 SHA-256 防重与空白扫描件识别）。
   - 流式输出回答并附带**原文引用溯源胶囊**；检索置信度过低时诚实拒答，杜绝编造校规。
2. **华农周课表同步与偏好感知智能排程（Zero-Conflict Planner）**
   - 深度适配华农 `1~12` 节标准作息，支持统一身份认证（CAS）/ Cookie 在线同步课表及离线标准快照无缝降级。
   - 支持从自然语言或课程群通知文本中自动提取 DDL，结合课表空闲窗口与**个人作息记忆**（如“避开早八后时段”“习惯晚上去三综自习”“周三晚社团例会规避”）生成 **0 冲突**自习时间块。
3. **显隐双通道个人长期记忆库（Transparent Memory Hub）**
   - **显式同步通道**：对话中说出“记住……”即时调用工具落库确认；**隐式异步通道**：对话结束后后台自动提炼学院年级、学习习惯与近期目标并推送更新微提示。
   - 独立“个人记忆中心”支持按**基础画像 / 学习习惯 / 近期目标**三维分类检索、同主题语义冲突自动覆盖、原地编辑修正与物理级一键遗忘。
4. **真实华农校园服务标准 MCP 封装（Model-Agnostic Tools）**
   - 零第三方依赖实现标准 MCP（JSON-RPC 2.0 over `stdio`）服务端，覆盖成绩/GPA、考试安排、空教室、图书馆馆藏、实时校巴、充电桩、寝室电量、南湖跑、健康云、学工请假及网费/电费/学费跳转，既可由内置后端自动桥接，也可直接挂载至 Claude Desktop、Cursor 等任意 AI 客户端。
5. **一套代码多端同构客户端（Flutter Multi-Platform）**
   - 基于 Flutter 3.24+ 与 Notion Calendar / Linear 克制灰阶设计语言（唯一华农青松绿 `#15803D` 强调色），支持桌面宽屏侧边栏与手机竖屏底部导航自适应切换，一套代码输出 Web 网页端与 Android / iOS 原生应用。

---

## 🏗️ 系统架构

```mermaid
flowchart LR
    subgraph Client["跨端表现层 (frontend/)"]
        WebApp["Flutter Web / Android / iOS"]
        Console["内置可视化联调台 (/console)"]
    end

    subgraph Host["智能体宿主与业务层 (backend/)"]
        API["FastAPI REST + 7帧实时 SSE"]
        Agent["LangGraph ReAct 编排引擎"]
        MemWorker["显隐双通道记忆与 0冲突排程器"]
        Bridge["MCPClientBridge 工具桥接器"]
    end

    subgraph Tools["校园与效率工具层 (src/leobuddy/)"]
        StdioMCP["标准 MCP Server (stdio)"]
        LocalTools["个人效率工具集 (RAG/DDL/记忆)"]
    end

    subgraph Infra["数据与外部服务"]
        DB[("SQLite / MySQL 8.0 + 双层知识库")]
        HZAU["华农 CAS / 本研教务 / 数智后勤"]
        LLM["OpenAI 兼容大模型网关 (支持 BYOK)"]
    end

    WebApp -->|"HTTP / ByteStream SSE"| API
    Console -->|"HTTP / SSE"| API
    API --> Agent
    Agent --> MemWorker
    Agent --> Bridge
    Bridge -->|"JSON-RPC 2.0"| StdioMCP
    Bridge --> LocalTools
    MemWorker --> DB
    LocalTools --> DB
    StdioMCP --> HZAU
    Agent --> LLM
```

---

## 📂 目录结构

```text
Leobuddy/
├── deploy.sh                 # 一键部署、启停守护、全量测试与 APK 打包脚本
├── .env.example              # 华农学号与密码环境变量模板（.env 自动忽略）
├── frontend/                 # Flutter 跨端客户端（Web / Android / iOS）
│   ├── lib/
│   │   ├── core/             # 亮色主题 Token、自适应导航壳层与全局状态
│   │   ├── features/         # 对话流组件、排程预览卡与 7x12 课表网格
│   │   └── screens/          # 登录演示页、AI对话页、课表日程页、个人记忆中心
│   └── test/                 # Flutter Widget 自动化测试集
├── backend/                  # FastAPI + LangGraph 智能体宿主后端
│   ├── app/
│   │   ├── agent/            # ReAct 推理状态流与 SSE 实时事件帧生成器
│   │   ├── api/              # Auth / Chat / Schedule / Memories / KB / HZAU / Tools 路由
│   │   ├── core/             # 配置、JWT 鉴权、BYOK 密钥加密与缓存
│   │   ├── db/               # SQLAlchemy 8张核心表模型与华农 Demo 种子数据
│   │   ├── mcp_client/       # MCP stdio/HTTP 动态工具发现与合并桥接器
│   │   ├── services/         # 双层知识库检索、0冲突排程算法与校园适配服务
│   │   └── static/           # 零构建内置可视化联调控制台 (console.html)
│   ├── public_kb/            # 预置华农本科生手册、保研转专业与选课政策语料
│   ├── FRONTEND_API_GUIDE.md # 前后端 REST / SSE 详细联调接口契约
│   └── tests/                # 后端单元与端到端集成测试套件
├── src/leobuddy/             # 零第三方依赖华农校园核心客户端与 MCP 服务端
│   ├── cas.py                # 统一身份认证（CAS SSO）RSA 加密会话器
│   ├── client.py             # 教务、成绩、考试、南湖跑、电费、空教室、图书馆客户端
│   ├── portal_services.py    # 校巴、充电桩、健康云、学工请假、网费、财务、场馆接口
│   ├── payments.py           # 学费、网费、电费缴费入口与支付跳转解析
│   └── mcp_server.py         # 标准 MCP (JSON-RPC 2.0 over stdio) 服务端实现
├── scripts/                  # MCP 启动入口与校园接口独立验证脚本
├── tests/                    # 校园客户端、加密与 MCP 协议单元测试
├── reverse/findings/         # 校园接口协议分析与 Agent 接口设计归档
└── docs/                     # 软件需求规格说明书 (SRS) 与软件概要设计说明书 (HLD)
```

---

## 🚀 快速开始（一键部署）

### 方式一：使用一键部署脚本（Linux / macOS / WSL2 推荐）

仓库根目录提供了全自动管理脚本 `deploy.sh`，可一键完成虚拟环境创建、依赖安装（自动兼容 `uv` 加速与清华源回退）、安全密钥生成、数据库与演示数据预热、MCP 桥接自检及后台守护启动：

```bash
# 1. 一键部署并启动服务（本机已安装 Flutter 时会自动构建托管 Web 端）
./deploy.sh up

# 2. 若本机未安装 Flutter SDK，可通过 Docker 自动编译并托管前端 Web 界面
./deploy.sh up --docker-web
```

启动成功后可直接访问：
- **Flutter Web 客户端**：`http://127.0.0.1:5173/`
- **后端内置可视化联调台**：`http://127.0.0.1:8000/`
- **Swagger OpenAPI 在线文档**：`http://127.0.0.1:8000/docs`
- **MCP 工具注册状态检查**：`http://127.0.0.1:8000/api/tools/status`
- **预置免配置演示账号**：学号 `2024317220001` / 密码 `demo123456`（或在登录页直接点击**「一键进入演示账号」**）

常用运维与构建子命令：

```bash
./deploy.sh status      # 查看前后端进程状态与已挂载的 AI 工具数量
./deploy.sh logs        # 实时跟踪前后端运行日志
./deploy.sh restart     # 重启所有服务（加 --rebuild-web 可强制重编前端）
./deploy.sh test        # 一键运行 MCP 单测 + 后端 pytest + Flutter 组件测试
./deploy.sh build-apk   # 一键打包 Android Release 安装包 (app-release.apk)
./deploy.sh down        # 优雅停止全部后台服务
```

---

### 方式二：分模块手动启动（全平台通用 / Windows PowerShell）

#### 1. 启动后端与 MCP 工具桥（`backend/`）

```bash
cd backend
python -m venv .venv
# Windows PowerShell: .venv\Scripts\Activate.ps1
# Linux / macOS:      source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env    # Windows 可用 copy .env.example .env
uvicorn app.main:app --reload --port 8000
```

> **配置大模型与校园账号（可选）**：
> - 在 `backend/.env` 中配置 `LLM_BASE_URL`、`LLM_API_KEY`、`LLM_MODEL`（支持 DeepSeek、通义千问、OpenAI 或本地 Ollama），也可在服务启动后通过 BYOK 接口 `/api/settings/llm` 动态配置加密保存。
> - 将 `backend/.env` 中的 `MCP_TRANSPORT` 设为 `stdio`，后端将自动拉起 `scripts/mcp_server.py` 合并全部 34+ 个校园与个人效率工具（无校园网环境自动回退本地 Mock 数据）。

#### 2. 启动或打包 Flutter 客户端（`frontend/`）

```bash
cd frontend
flutter pub get
flutter run -d chrome          # 开发调试运行 Web 端
flutter build apk --release    # 编译生成 Android 安装包
```

---

## 🔌 MCP 服务端接入（供任意 AI 客户端调用）

`src/leobuddy/mcp_server.py` 提供了**零第三方依赖**的标准 `stdio` MCP 服务端，无需启动 Web 前后端即可直接挂载至 Claude Desktop、Cursor、Windsurf、Cline 等任意支持 MCP 的客户端：

### 1. 客户端配置示例

```json
{
  "mcpServers": {
    "leobuddy-campus": {
      "command": "python",
      "args": ["/absolute/path/to/Leobuddy/scripts/mcp_server.py"],
      "env": {
        "HZAU_USERNAME": "你的华农学号",
        "HZAU_PASSWORD": "你的密码"
      }
    }
  }
}
```

> 也可省略 `env` 字段，改为在项目根目录 `.env` 中配置 `HZAU_USERNAME` 与 `HZAU_PASSWORD`（`.env` 已被 `.gitignore` 忽略），或仅使用免登录公开校园工具。会话令牌缓存在本地 `.state/mcp.session.json`，返回报文绝不回显明文凭据。

### 2. 已封装的校园 MCP 工具清单

- **免登录实时工具**：`campus_bus_routes`、`campus_bus_realtime`、`campus_charger_status`、`campus_charger_places`、`campus_free_rooms`、`campus_dorm_power_rooms`、`campus_library_search`、`campus_guides`、`campus_venue_banners`
- **教务与宿舍工具**（校园网/VPN 及「狮山有你」登录态）：`campus_scores`、`campus_exams`、`campus_timetable`、`campus_southlake_run`、`campus_dorm_power_value`
- **门户与数智后勤工具**（CAS 统一认证登录态）：`campus_health_test_scores`、`campus_health_pe_scores`、`campus_health_lake_run`、`campus_health_test_orders`、`campus_leave_services`、`campus_leave_applications`、`campus_network_overview`、`campus_finance_overview`、`campus_payment_entries`、`campus_venue_query`
- **会话控制工具**：`campus_login_app`、`campus_send_sms_code`、`campus_submit_sms_code`

---

## 🧪 测试与快速验证

```bash
# 1. 运行校园客户端与 MCP 协议单元测试（零外部依赖）
python -m unittest discover -s tests -v

# 2. 运行后端 API、SSE 流、排程零冲突与数据隔离测试
cd backend && pytest tests/ -v

# 3. 运行 Flutter 响应式壳层与四大核心视图测试
cd frontend && flutter test

# 4. 独立验证校园公开接口与缴费入口（仅检查跳转链接，不发起真实支付）
python scripts/verify_api.py --public-only
python scripts/verify_payment.py
```

---

## 📚 工程与设计文档

- [《LeoBuddy 软件需求规格说明书 (SRS v1.1)》](./docs/LeoBuddy_软件需求规格说明书.md)
- [《LeoBuddy 软件概要设计说明书 (HLD v1.1)》](./docs/LeoBuddy_软件概要设计说明书.md)
- [《Flutter 客户端 ↔ FastAPI 后端联调接口手册》](./backend/FRONTEND_API_GUIDE.md)
- [《校园应用接口规范说明》](./reverse/findings/apk-api-spec.md) · [《门户与后勤服务接口规范》](./reverse/findings/portal-services-api-spec.md) · [《Agent 工具接口设计》](./reverse/findings/agent-interface-design.md)

---

## 🛡️ 分支与安全规范

- **分支约定**：`main` 为稳定发布主分支；`dev` 为日常联调分支；`feat/*` 为各模块特性分支。
- **安全红线**：严禁向仓库提交 `.env`、`*.session.json`、`.state/`、`secrets/`、本地数据库 `*.db`、原始 `.apk`/`.wxapkg` 及解包反编译目录。
