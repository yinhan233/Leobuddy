# 通用 AI 调用接口层设计规范

本文档定义面向任意 AI 模型或外部 Agent 运行时的标准化校园服务调用接口，做到**模型无关、协议标准、凭据隔离**。

## 1. 设计原则

- **模型无关（Model-Agnostic）**：核心业务封装为纯标准服务（Python SDK / HTTP API / MCP Server / CLI JSON 接口），不绑定任何特定模型厂商 SDK 或提示词格式。
- **凭据最小暴露**：AI 调用层不直接读取用户明文密码；登录、RSA 加密及 `portalToken` / `jwxtToken` 刷新全部在本地客户端/服务层内部完成，工具入参只接收业务查询条件。
- **确定性结构化返回**：所有接口返回统一 JSON 信封，包含状态标识、错误码与结构化数据字段，便于任何 AI 解析与二次推理。

## 2. 推荐分层架构

```text
任意 AI / Agent 运行时（MCP Client / Function Calling / CLI）
        │
        ▼  标准工具契约（JSON Schema）
接口适配层（MCP Server / FastAPI HTTP Service / CLI）
        │
        ▼  统一服务接口
核心校园客户端（CampusClient）
  ├── auth: RSA 加密登录、MFA 交互回调、TokenStore 持久化与自动续期
  ├── academic: 成绩、考试、课表、空教室、蹭课
  ├── life: 南湖跑统计、寝室电量
  └── library: 馆藏检索、借阅状态详情
        │
        ▼  HTTPS (校园网 / VPN)
https://lion.hzau.edu.cn/app/v2/*
```

## 3. 首批标准工具集（Tool Contracts）

| 工具名 | 对应底层接口 | 关键入参 | 核心输出 |
| --- | --- | --- | --- |
| `auth_login` | `POST /bind` | `username`, `password`（或由本地密钥库注入） | 登录状态 / 是否需 `mfa_session_id` |
| `auth_send_sms` | `POST /sendCode` | `session_id` | 短信发送状态 |
| `auth_verify_sms` | `POST /submitCode` | `session_id`, `sms_code` | 登录成功状态 |
| `query_scores` | `POST /score` | `year`（可选，默认当前学年）, `term`（可选） | 课程成绩、学分、绩点列表及统计汇总 |
| `query_exams` | `POST /exam` | `year`（可选）, `term`（可选） | 考试时间、地点、座位号列表 |
| `query_timetable` | `POST /timetable` | `year`, `term` | 学期开学日期与课程周表 |
| `query_southlake_run` | `POST /southlake` | 无（使用已登录账号） | 个人南湖跑分学期达标次数与明细 |
| `query_dorm_power` | `GET /power/rooms` + `POST /power/value` | `build_name`, `floor_name`, `room_name` 或 `room_code` | 剩余电量与抄表时间 |
| `query_free_rooms` | `GET /freeroom` | `date`, `building`, `block`（可选）, `floor` | 按节次映射的空闲教室列表 |
| `get_payment_link` | `CampusPaymentService` | `fee_type`（tuition/network/electricity）, `channel`（alipay/wechat/wecom） | 官方缴费或支付跳转链接；只返回链接，不提交订单、不代扣款 |
| `search_library` | `GET /library/books` + `GET /library/detail` | `keyword`, `search_type`, `page` | 图书列表与馆藏索书号/可借状态 |

## 4. 安全与配置规范

- 账号密码及本地 Token 缓存仅存放在 `.env`、`secrets/` 或系统凭据库中，并确保已被 `.gitignore` 忽略。
- 所有工具返回结果中应过滤或脱敏 `portalToken`、`jwxtToken` 与密码密文，避免会话令牌泄漏到上下文日志中。
