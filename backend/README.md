# LeoBuddy 后端服务（`backend/`）

面向华中农业大学在校生的个人校园生活智能体后端服务（FastAPI + SQLAlchemy + 通用 AI 工具接口），与前端 `frontend/` 及工具库 `mcp_server/` 解耦协作。

## 核心能力

1. **统一身份认证与 Demo 极速体验**（`/api/auth/*`）：学号登录、JWT 鉴权、一键加载华农信科院 Demo 角色。
2. **华农校园服务适配层**（`/api/hzau/*`）：
   - 统一身份认证（`cas-paas.hzau.edu.cn`）RSA 加密登录与验证码刷新（密码绝不落盘）
   - 本研一体化平台（`byjxyt.hzau.edu.cn`）课表、成绩/GPA、考试安排、空闲教室查询
   - 校园跑进度可插拔适配层（`/api/hzau/campus-run`）与 `.ics` 课表离线导入
   - 均支持在线异常或无校内网络时自动降级到本地标准 Mock 快照
3. **通用 AI Tool 调用接口**（`/api/tools/*`）：
   - `GET /api/tools/schemas`：返回标准 Function Calling JSON Schema，方便任意外部 AI / Agent 自动发现
   - `POST /api/tools/invoke`：统一工具执行端点，直接返回结构化 JSON
4. **个人智能体与业务接口**（`/api/chat/*`、`/api/schedule/*`、`/api/memories/*`、`/api/kb/*`）：完整覆盖概要设计说明书定义的 REST/SSE 契约与 8 张关系表。

## 本地启动

```bash
cd backend
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
copy .env.example .env
uvicorn app.main:app --reload --port 8000
```

启动后访问 `http://127.0.0.1:8000/docs` 查看交互式 OpenAPI 文档。

## 运行测试

```bash
pytest tests/ -v
```
