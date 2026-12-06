# LeoBuddy Flutter v1.1 ↔ FastAPI 后端联调接口手册

> **默认地址**：`http://127.0.0.1:8000`  
> **Swagger 在线文档**：`http://127.0.0.1:8000/docs`  
> **内置可视化联调台**：`http://127.0.0.1:8000/`  
> **Flutter Web CORS**：已配置全放行，并显式暴露响应头 `X-Session-Id`。

---

## 1. 认证与用户档案（Auth）

除登录接口和免登录校园公共接口外，业务接口均在请求头携带：`Authorization: Bearer <access_token>`。

| 接口 | 方法 | 请求体 / 参数 | 返回关键字段 |
| :--- | :--- | :--- | :--- |
| `/api/auth/demo-login` | `POST` | `{"preset_role": "cs_junior_2024"}` | `access_token`, `user` |
| `/api/auth/login` | `POST` | `{"student_no": "...", "password": "..."}` | `access_token`, `user` |
| `/api/auth/me` | `GET` | Header JWT | `user_id`, `student_no`, `username`, `college`, `major_grade`, `memory_count`, `document_count` |
| `/api/hzau/login-init` | `GET` | 无 | `session_id`, `captcha_required`, `captcha_image_b64` |
| `/api/hzau/captcha` | `GET` | `?session_id=...` | `captcha_image_b64` |
| `/api/hzau/login-sync` | `POST` | `{"username", "password", "session_id", "captcha", "replace_existing": true}` | `hzau_session_id`, `user_name`, `org_name`, `synced_courses`, `courses` |
| `/api/hzau/env-login-sync` | `POST` | 无（本地开发便捷通道） | `access_token`, `hzau_session_id`, `user`, `synced_courses` |

---

## 2. 用户自定义模型 API Key 设置窗口（BYOK）

| 接口 | 方法 | 说明 |
| :--- | :--- | :--- |
| `/api/settings/llm` | `GET` | 查询当前生效模型、来源（`user_byok` / `system_default` / `local_fallback`）及脱敏掩码 `api_key_masked` |
| `/api/settings/llm` | `PUT` | 加密保存用户自定义的 `provider_name`, `base_url`, `model_name`, `vlm_model`, `api_key`, `is_active` |
| `/api/settings/llm/test` | `POST` | 一键测活连通性，返回 `{"ok": true, "latency_ms": 980, "reply_preview": "OK"}` |
| `/api/settings/llm` | `DELETE` | 清除自定义配置，回退默认配置 |

默认提供 DeepSeek `deepseek-flash`。演示模式可直接向 `/api/settings/llm/test` 提交自己的 DeepSeek API Key 测试连接。演示配置由客户端保留在本次会话中。

---

## 3. AI 流式对话（Tab 1 · Flutter `ByteStream` SSE）

- **演示文字对话**：`POST /api/chat/demo`，提交 `api_key`、`model_name`、`prompt`，并可附带最近 10 条 `history`。返回 `reply` 和 `model`。
- **流式对话**：`POST /api/chat/stream`
  - 请求体：`{"session_id": "可选UUID", "prompt": "用户问题", "image_id": "可选图片ID"}`
  - 响应头：`Content-Type: text/event-stream; charset=utf-8`、`Cache-Control: no-cache`、`X-Accel-Buffering: no`、`X-Session-Id: <uuid>`
  - **7 类标准 SSE 事件帧**：
    1. `event: tool_call` → `{"tool": "campus_rag_search", "status": "running" | "completed", "arguments": {...}, "duration_ms": 320}`
    2. `event: citations` → `{"citations": [{"doc_title", "page_or_sec", "score", "snippet", "source_type"}]}`
    3. `event: plan_preview` → `{"plan_id", "conflict_warning", "shortfall_minutes", "allocated_minutes", "blocks": [...]}`
    4. `event: token` → `{"text": "增量回答文本"}`
    5. `event: memory_updated` → `{"count": 1, "category": "GOAL" | "HABIT" | "PROFILE", "items": [...]}`
    6. `event: error` → `{"message": "..."}`
    7. `event: done` → `{"status": "ok", "model": "deepseek-flash", "source": "..."}`
- **会话管理**：
  - `GET /api/chat/sessions?limit=20`
  - `GET /api/chat/sessions/{session_id}/messages`
  - `DELETE /api/chat/sessions/{session_id}`
- **图片上传（多模态问答）**：`POST /api/chat/upload-image`（`multipart/form-data`, 字段 `image`, PNG/JPG/WEBP ≤ 10MB）→ `{"image_id": "..."}`

---

## 4. 双层校园知识库（KB）

- `POST /api/kb/upload`（`multipart/form-data`, 字段 `file`, PDF/MD/TXT ≤ 20MB）：支持 PyPDF 文本提取、SHA-256 防重（返回 `duplicate: true`）、空白扫描件拦截（返回 `status: "LIMITED"`）
- `GET /api/kb/documents`：获取当前用户私有文档列表
- `DELETE /api/kb/documents/{doc_id}`：物理删除私有文档（严格 `user_id` 隔离）
- `GET /api/kb/search?query=...&include_private=true&top_k=4`：返回 `{"low_confidence": bool, "citations": [...]}`

---

## 5. 课表与 DDL 智能排程（Tab 2）

- `GET /api/schedule/weekly?week_no=14`：返回 `week_start_date`、`week_end_date`、`section_timings`（1~12 节钟点表）、`courses[]`、`study_blocks[]`、`avoidance_blocks[]`（记忆规避块，如“周三晚社团例会”）、`conflict_summary`
- `POST /api/schedule/sync`：`{"mode": "CAS" | "COOKIE" | "MOCK", "semester": "2026-2027-1", "cookie_str": ""}`（超时/无效自动降级并返回 `fallback_triggered`）
- `GET /api/schedule/tasks?status=ALL`、`POST /api/schedule/tasks`、`PATCH /api/schedule/tasks/{task_id}/status`、`DELETE /api/schedule/tasks/{task_id}`
- `POST /api/schedule/plan/preview`：结合固定课表与个人记忆生成 0 冲突排程预览与撞车预警
- `POST /api/schedule/plan/confirm`：强制执行 `[start_time, end_time)` 秒级冲突校验，撞课返回 **`409 Conflict`**，无冲突则原子落库
- `PATCH /api/schedule/blocks/{block_id}`：供前端「微调时段」按钮使用，支持修改起止时间与推荐地点（同样强制 0 冲突校验，冲突返回 `409`）

---

## 6. 个人记忆中心

- `GET /api/memories/stats`：返回实时分类计数 `{"ALL": 4, "PROFILE": 1, "HABIT": 2, "GOAL": 1}`
- `GET /api/memories?category=ALL|PROFILE|HABIT|GOAL&keyword=` 返回 `expires_at` 与 `is_expired`，可在记忆中心查看和续期。
- `POST /api/memories` 接收分类、内容及可选的 `expires_at`。使用带时区的 ISO 8601 时间，例如 `2026-12-21T00:00:00+08:00`。传 `null` 表示长期有效。
- `PUT /api/memories/{memory_id}` 更新内容或有效期。请求省略 `expires_at` 时沿用原期限。
- `DELETE /api/memories/{memory_id}`
- `DELETE /api/memories/clear-all?confirm=true`（不传 `confirm=true` 返回 `400`）

聊天中的新增、更新和遗忘通过 `memory_updated` 通知，`items[].action` 对应 `INSERTED`、`MERGED` 或 `DELETED`。问答按当前时间读取有效记忆，排程按候选时段的开始时间使用适用的偏好。

---

## 7. 真实华农校园生活接口（与同学 MCP 服务端打通）

- **本研教务**：`GET /api/hzau/grades?session_id=...`、`GET /api/hzau/exams?session_id=...`
- **南湖跑（狮山有你通道，与健康云分离）**：`GET /api/hzau/southlake-run`
- **健康云（门户 CAS 独立通道）**：`GET /api/hzau/health/{test-scores|pe-scores|lake-run|test-orders}`
- **寝室电量（须绑定真实寝室，无假默认）**：
  1. 查楼栋房间码：`GET /api/hzau/dorm-power/rooms?build_name=博01栋&floor_name=1楼`
  2. 绑定寝室：`PUT /api/hzau/subscriptions/dorm_power`（`{"building": "博01栋", "floor": "1楼", "room": "101"}`）
  3. 查真实电量：`GET /api/hzau/dorm-power`（未绑定返回 `400` 引导绑定）
- **免登录实时校园服务**：
  - `GET /api/hzau/empty-rooms?site_name=三教A1`
  - `GET /api/hzau/library/search?keyword=机器学习`
  - `GET /api/hzau/bus/routes`、`GET /api/hzau/bus/realtime`
  - `GET /api/hzau/chargers?group_keyword=博园`
  - `GET /api/hzau/payments`
- **后勤与学工（CAS）**：`GET /api/hzau/network`、`GET /api/hzau/finance`、`GET /api/hzau/leave/services`、`GET /api/hzau/leave/applications`
- **通用外部 AI 工具协议**：`GET /api/tools/status`、`GET /api/tools/schemas`（34 个去重工具）、`POST /api/tools/invoke`
