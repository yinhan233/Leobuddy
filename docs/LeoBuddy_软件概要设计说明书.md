<div align="center">

# 华中农业大学
### HUAZHONG AGRICULTURAL UNIVERSITY

<br/>

# 《LeoBuddy（狮搭）》
# 软 件 概 要 设 计 说 明 书

<br/>

**2026-12**

</div>

---

## 版本变更历史

| 版本 | 提交日期 | 主要编制人 | 审核人 | 版本说明 |
| :--- | :--- | :--- | :--- | :--- |
| 1.0 | 2026年12月6日 | 前端组、后端组、MCP工具库组、测试与路演组（yinhan233 等） | 测试与路演组 | 初版概要设计基线。确立四层解耦体系架构，完整定义模块类图、用户界面原型、MCP 与 REST/SSE 接口契约、物理表结构、需求交叉索引及集成测试方案。 |
| 1.1 | 2026年12月6日 | 前端组、后端组、MCP工具库组、测试与路演组（yinhan233 等） | 测试与路演组 | 将客户端表现层升级为 Flutter 3.x（Dart 3 + Material 3 + Riverpod）全平台跨端架构，支持一套代码同时构建 Web 网页端、Android APK 与 iOS 应用；补充跨端内存字节流上传（禁调 `dart:io`）、`ByteStream` SSE 解析及宽窄屏自适应导航壳层设计。 |

---

## 目 录

- [1 引言](#1-引言)
  - [1.1 编写目的](#11-编写目的)
  - [1.2 范围](#12-范围)
    - [1.2.1 系统目标](#121-系统目标)
    - [1.2.2 主要软件需求](#122-主要软件需求)
    - [1.2.3 软件设计约束、限制](#123-软件设计约束限制)
  - [1.3 术语和缩略词](#13-术语和缩略词)
  - [1.4 参考资料](#14-参考资料)
- [2 体系结构设计](#2-体系结构设计)
  - [2.1 需求复审](#21-需求复审)
  - [2.2 软件体系结构](#22-软件体系结构)
  - [2.3 模块设计](#23-模块设计)
- [3 接口设计](#3-接口设计)
  - [3.1 用户接口](#31-用户接口)
    - [3.1.1 登录与 Demo 角色体验界面设计](#311-登录与-demo-角色体验界面设计)
    - [3.1.2 AI 对话助手界面设计（Tab 1）](#312-ai-对话助手界面设计tab-1)
    - [3.1.3 课表与日程中心界面设计（Tab 2）](#313-课表与日程中心界面设计tab-2)
    - [3.1.4 个人记忆中心界面设计（Tab 3）](#314-个人记忆中心界面设计tab-3)
  - [3.2 外部接口](#32-外部接口)
  - [3.3 内部接口](#33-内部接口)
    - [3.3.1 内部模块间关系](#331-内部模块间关系)
    - [3.3.2 接口数据描述](#332-接口数据描述)
- [4 数据设计](#4-数据设计)
  - [4.1 数据结构](#41-数据结构)
  - [4.2 文件和数据库结构](#42-文件和数据库结构)
- [5 需求交叉索引](#5-需求交叉索引)
- [6 测试部分](#6-测试部分)
  - [6.1 模块集成测试策略](#61-模块集成测试策略)
  - [6.2 一级核心模块集成测试用例](#62-一级核心模块集成测试用例)

---

# 1 引言

## 1.1 编写目的

本《软件概要设计说明书》旨在将《LeoBuddy（狮搭）软件需求规格说明书》中定义的业务需求转化为清晰、可落地的软件体系架构、模块包划分、内外接口协议及数据库逻辑结构，作为项目进入详细设计、并行编码与系统联调阶段的核心技术依据。

结合本项目**“1 名前端 + 1 名后端 + 1 名工具库 + 1 名测试与 PPT”**的四人敏捷协作模式，本文档对各角色的预期指导作用如下：
1. **前端/跨端客户端开发工程师**：依据第 3.1 节用户接口线框原型与第 3.3.2 节前后端 RESTful/SSE 接口路由表，基于 Flutter 3.x + Material 3 + Riverpod 独立完成一套代码兼容 Web、Android 与 iOS 的多 Tab 视图及富交互卡片 Widget 开发，支持基于接口契约先行 Mock 联调。
2. **后端与智能体编排工程师**：依据第 2.2 节 `agentOrchestrator` 包设计类图与第 4 章数据结构，构建 FastAPI 网关（含 Flutter Web CORS 跨域配置）、LangGraph ReAct 状态图、MCP Client 宿主调用器及显隐双通道异步记忆调度器。
3. **MCP 工具库开发工程师**：依据第 3.3.2 节 MCP 工具 JSON Schema 协议表，在完全解耦的 `mcp_server/` 目录中独立实现校园双层 RAG、双模 `CampusAdapter` 课表同步、多源 DDL 提取与智能排程算法。
4. **测试与路演工程师**：依据第 5 章需求交叉索引与第 6 章模块集成测试方案，使用 MCP Inspector、pytest、`flutter test` 在 Web 浏览器及 Android 真机 APK 上开展分层验证，并提炼架构亮点支撑赛事路演展示。

## 1.2 范围

### 1.2.1 系统目标

《LeoBuddy（狮搭）》面向华中农业大学在校学生，针对校情政策查阅繁琐易遇大模型幻觉、课程群通知 DDL 散乱难排程、传统问答工具缺乏个人长期上下文记忆三大痛点，构建一款轻量化、本地优先、透明可控的个人校园生活智能体（Personal Agent）。系统打通“懂校情规则（双层 RAG 溯源问答）→ 懂个人习惯（显隐双通道长期记忆）→ 替用户规划时间（双模课表与偏好感知排程）”的完整闭环，显著提升华农学子的日常学业与时间管理效率。

### 1.2.2 主要软件需求

本概要设计严格覆盖《软件需求规格说明书》中的全部核心需求：
1. **功能需求**：
   - **校园知识库智能问答功能（F1）**：支持华农公共政策库与用户上传私有文档（PDF/MD）混合向量检索、原文引用溯源输出及通知海报/表格图片多模态问答；
   - **课表与 DDL 智能编排功能（F2）**：支持基于 `CampusAdapter` 的华农 1~12 节课表双模同步（教务 Cookie 抓取与本地标准 Mock 快照无缝降级）、自然语言/群通知长文本/截图多源 DDL 抽取，以及结合课表空档与个人记忆偏好的无冲突时间块排程；
   - **个人长期记忆库管理功能（F3）**：支持对话中显式口令同步写入与对话后后台异步隐式抽取双通道沉淀，提供按“基础画像、学习习惯、近期目标”分类的可视化增删改查与一键物理遗忘。
2. **非功能需求**：首字流式响应时间 ≤ 1.5s~3.0s，本地向量检索 ≤ 300ms，排程冲突漏检率为 0%；支持 OpenAI 兼容模型网关热切换与零外部中间件的本地快速部署。

### 1.2.3 软件设计约束、限制

1. **周期与协作约束**：核心系统需在 48~72 小时黑客松周期内完成开发与联调，架构设计必须采用标准协议隔离后端编排与工具实现，消除跨人等待瓶颈。
2. **经济与部署约束**：默认采用 `SQLite + 嵌入式 ChromaDB + 内存缓存` 实现单机零成本一键启动，同时通过 `SQLAlchemy ORM` 与配置注入保持对 `MySQL 8.0 + Redis` 生产环境的无缝兼容。
3. **外部环境与合规约束**：针对校园内网限制与教务系统反爬策略，所有外部教务调用必须包裹超时熔断与本地华农标准快照降级逻辑；用户个人记忆与私有文档在数据库及向量库层面强制绑定 `user_id` 过滤隔离。
4. **Flutter 跨端同构实现约束**：为确保同一套 Dart 代码在 Web 浏览器沙箱与 Android/iOS 原生端零报错运行，客户端文件与图片选择必须基于内存字节流（`Uint8List`）读写，严禁直接依赖 `dart:io` 本地文件路径接口；后端 FastAPI 必须配置标准 `CORSMiddleware` 允许 Flutter Web 端跨域流式通信。

## 1.3 术语和缩略词

1. **MCP Host / Client / Server**：MCP 架构中的三类核心角色；本项目后端 `leobuddy-backend` 充当 Host 与 Client，工具库 `leobuddy-mcp-server` 充当独立工具提供方 Server。
2. **FastMCP**：Python 生态构建标准化 MCP Server 的高层框架，利用类型注解与 Pydantic 自动生成工具 JSON Schema。
3. **StateGraph**：LangGraph 中的核心有向图抽象，通过共享 `TypedDict` 状态对象在推理节点（Agent Node）与工具执行节点（Tool Node）间流转控制权。
4. **DTO（Data Transfer Object，数据传输对象）**：前后端及模块边界之间基于 Python Pydantic `BaseModel` 与 Dart 数据模型类（`fromJson/toJson`）定义的强类型数据契约。
5. **TTFT（Time To First Token，首字响应时间）**：从前端发起对话请求至接收到服务端推送的第一个有效回答字符之间的延迟时间。

## 1.4 参考资料

[1] LeoBuddy 项目组. LeoBuddy（狮搭）软件需求规格说明书[R]. 武汉: 华中农业大学, 2026.
[2] 窦万峰. 软件工程方法与实践(第三版)[M]. 北京: 机械工业出版社, 2016.
[3] 全国信息技术标准化技术委员会. 计算机软件文档编制规范: GB/T 8567-2006[S]. 北京: 中国标准出版社, 2006.
[4] Anthropic. Model Context Protocol Specification[EB/OL]. https://modelcontextprotocol.io/specification, 2025-11-20.
[5] Ramírez S. FastAPI Official Documentation[EB/OL]. https://fastapi.tiangolo.com/, 2026-02-10.
[6] Google Flutter Team. Flutter Multi-Platform Documentation[EB/OL]. https://docs.flutter.dev/, 2026-02-01.

---

# 2 体系结构设计

## 2.1 需求复审

依据《LeoBuddy 软件需求规格说明书》，设计团队采用面向对象分析与设计方法对需求模型进行了工程化复审与精化：
1. **用例边界精化**：将轻量级“学号登录与 Demo 角色一键加载”提取为全局前置支撑能力，不混入三大核心业务用例内部；在“个人长期记忆库管理”中明确区分了对话主链路内的“显式指令同步写入”与不阻塞主响应的“对话后异步隐式抽取”；在“课表同步”中明确了在线失败向本地标准快照的自动降级关系。复审精化后的系统整体用例图如图 1 所示。
2. **领域类模型精化**：提取统一的 `User`、`CourseItem`、`DDLTask`、`StudyTimeBlock`、`MemoryItem`、`KnowledgeDocument`、`ChatSession` 核心领域实体，消除跨模块重复定义。其中 `User` 与 `CourseItem`、`DDLTask`、`MemoryItem`、`KnowledgeDocument`、`ChatSession` 均为 `1:N` 关联；`DDLTask` 与 `StudyTimeBlock` 为 `1:N` 组合关系（删除父任务时级联清理子时间块）；智能排程服务同时依赖 `CourseItem`（硬性时间占用约束）与 `MemoryItem`（软性作息与地点偏好约束）。复审精化后的核心领域业务类总图如图 2 所示。

```mermaid
flowchart LR
    Student(["👤 华农学生用户"])
    LLM(["🤖 OpenAI兼容网关 (LLM/VLM/Embedding)"])
    JW(["🏫 华农教务系统 / 本地Mock源"])

    subgraph RefinedSystem["LeoBuddy 复审精化用例模型"]
        direction TB
        subgraph M1["模块一：校园知识库智能问答"]
            R1_1(["混合检索公共校规与私有文档"])
            R1_2(["输出政策原文引用溯源胶囊"])
            R1_3(["上传培养方案PDF/MD切片入库"])
            R1_4(["解析通知海报/表格截图问答"])
        end

        subgraph M2["模块二：课表与DDL智能编排"]
            R2_1(["CampusAdapter双模同步1-12节课表"])
            R2_2(["从对话/群通知/截图结构化抽取DDL"])
            R2_3(["结合课表空档与记忆偏好生成时间块"])
            R2_4(["校验时间重叠与输出撞车预警"])
        end

        subgraph M3["模块三：个人长期记忆库管理"]
            R3_1(["显式口令同步调用MCP写入记忆"])
            R3_2(["后台异步抽取对话隐式画像并推角标"])
            R3_3(["记忆中心三维分类检索与行内编辑"])
            R3_4(["物理级一键遗忘同步清理向量库"])
        end
    end

    Student --> R1_1
    Student --> R1_3
    Student --> R2_1
    Student --> R2_2
    Student --> R3_1
    Student --> R3_3
    Student --> R3_4

    R1_1 -.->|"<<include>>"| R1_2
    R1_1 -.->|"<<extend>>"| R1_4
    R2_2 -.->|"<<include>>"| R2_3
    R2_3 -.->|"<<include>>"| R2_4
    R1_1 -.->|"<<trigger>>"| R3_2
    R2_2 -.->|"<<trigger>>"| R3_2

    R1_1 --> LLM
    R1_3 --> LLM
    R1_4 --> LLM
    R2_1 --> JW
    R2_2 --> LLM
    R3_2 --> LLM

    classDef actor fill:#FEF3C7,stroke:#D97706,stroke-width:2px,color:#78350F
    classDef uc1 fill:#E0F2FE,stroke:#0284C7,stroke-width:1.5px,color:#0C4A6E
    classDef uc2 fill:#DCFCE7,stroke:#16A34A,stroke-width:1.5px,color:#14532D
    classDef uc3 fill:#FCE7F3,stroke:#DB2777,stroke-width:1.5px,color:#831843
    class Student,LLM,JW actor
    class R1_1,R1_2,R1_3,R1_4 uc1
    class R2_1,R2_2,R2_3,R2_4 uc2
    class R3_1,R3_2,R3_3,R3_4 uc3
```

<div align="center"><b>图 1 复审精化后的《LeoBuddy》整体用例图</b></div>

```mermaid
classDiagram
    class User {
        +Int userId
        +String studentNo
        +String username
        +String college
        +String majorGrade
        +Boolean isDemo
    }

    class CourseItem {
        +Int courseId
        +String courseName
        +String location
        +Int dayOfWeek
        +Int sectionStart
        +Int sectionEnd
        +String weekType
    }

    class DDLTask {
        +Int taskId
        +String title
        +String courseName
        +DateTime deadline
        +Int estimatedMinutes
        +String priority
        +String status
    }

    class StudyTimeBlock {
        +Int blockId
        +String subTitle
        +DateTime startTime
        +DateTime endTime
        +String suggestedLocation
        +String planReason
    }

    class MemoryItem {
        +Int memoryId
        +String category
        +String content
        +String sourceType
        +String vectorId
    }

    class KnowledgeDocument {
        +String docId
        +String docName
        +String fileHash
        +Int chunkCount
        +String status
    }

    class ChatSession {
        +String sessionId
        +String title
        +List~ChatMessage~ messages
    }

    User "1" --> "many" CourseItem : 拥有课表(1:N)
    User "1" --> "many" DDLTask : 管理待办(1:N)
    DDLTask "1" *-- "many" StudyTimeBlock : 组合时间块(1:N)
    User "1" --> "many" MemoryItem : 沉淀记忆(1:N)
    User "1" --> "many" KnowledgeDocument : 上传私有文档(1:N)
    User "1" --> "many" ChatSession : 发起会话(1:N)
    StudyTimeBlock ..> CourseItem : 避让固定课程节次
    StudyTimeBlock ..> MemoryItem : 依据个人作息与地点偏好生成
```

<div align="center"><b>图 2 复审精化后的核心领域业务类图</b></div>

---

## 2.2 软件体系结构

结合面向对象分层架构原则与四人角色解耦诉求，系统采用**“跨端表现层（Flutter Web/Android/iOS UI）— 智能体宿主与业务服务层（Backend Host）— MCP 标准技能工具层（MCP Tool Server）— 数据与模型基础设施层（Infrastructure）”**四层松耦合软件体系结构。整体架构包图如图 3 所示。

```mermaid
flowchart TB
    subgraph UI_Layer["1. 跨端表现层 (leobuddy_app | Flutter 3 + Material 3 + Riverpod)"]
        direction LR
        AuthPage["authView - 登录与Demo体验"]
        ChatTab["chatWorkspacePage - Tab1 AI对话助手"]
        SchedTab["scheduleBoardPage - Tab2 课表与日程中心"]
        MemTab["memoryHubPage - Tab3 个人记忆中心"]
        CardComp["richCardsPkg - 引用胶囊/排程预览/工具态组件"]
    end

    subgraph Backend_Layer["2. 智能体宿主与业务层 (leobuddy-backend | FastAPI + LangGraph)"]
        direction LR
        APIGateway["apiRoutersPkg - Auth/ChatSSE/Schedule/Memory路由"]
        Orchestrator["agentOrchestratorPkg - LangGraph ReAct图与上下文装配"]
        AsyncWorker["implicitMemoryWorker - 对话后异步记忆提炼器"]
        MCPClientHost["mcpClientBridge - MCP工具动态发现与JSON-RPC调用"]
        RepoPkg["repositoriesPkg - SQLAlchemy仓储与双模Cache"]
    end

    subgraph MCP_Layer["3. MCP 标准技能工具层 (leobuddy-mcp-server | FastMCP)"]
        direction LR
        RAGPack["ragSkillPack - 双层向量检索/PDF分块/多模态解析"]
        SchedPack["scheduleSkillPack - CampusAdapter双模同步/DDL抽取/排程算法"]
        MemPack["memorySkillPack - 记忆向量去重合并/检索/物理清理"]
    end

    subgraph Infra_Layer["4. 数据与模型基础设施层 (Infrastructure)"]
        direction LR
        RDBMS[("💾 SQLite / MySQL 8.0 关系业务表")]
        VectorDB[("🗄️ 嵌入式 ChromaDB 公共库/私有库/记忆向量")]
        CacheStore[("⚡ MemoryTTLCache / Redis 排程草稿与会话缓存")]
        LLMGateway["🤖 OpenAI兼容模型网关 - 云端API / 本地Ollama"]
        CampusSource["🏫 华农教务 / 本地Mock快照"]
    end

    ChatTab --> CardComp
    SchedTab --> CardComp
    AuthPage -->|"HTTP REST"| APIGateway
    ChatTab -->|"HTTP REST / SSE"| APIGateway
    SchedTab -->|"HTTP REST"| APIGateway
    MemTab -->|"HTTP REST"| APIGateway

    APIGateway --> Orchestrator
    APIGateway --> RepoPkg
    Orchestrator --> MCPClientHost
    Orchestrator -.->|"后台非阻塞派发"| AsyncWorker
    AsyncWorker --> MCPClientHost

    MCPClientHost -->|"MCP Protocol"| RAGPack
    MCPClientHost -->|"MCP Protocol"| SchedPack
    MCPClientHost -->|"MCP Protocol"| MemPack

    RepoPkg --> RDBMS
    RepoPkg --> CacheStore
    RAGPack --> VectorDB
    RAGPack --> LLMGateway
    SchedPack --> CampusSource
    SchedPack --> LLMGateway
    SchedPack --> RDBMS
    MemPack --> VectorDB
    MemPack --> RDBMS
    MemPack --> LLMGateway
    Orchestrator --> LLMGateway

    classDef ui fill:#E0F2FE,stroke:#0284C7,stroke-width:2px,color:#0C4A6E
    classDef be fill:#DCFCE7,stroke:#16A34A,stroke-width:2px,color:#14532D
    classDef mcp fill:#F3E8FF,stroke:#9333EA,stroke-width:2px,color:#4C1D95
    classDef infra fill:#FEF3C7,stroke:#D97706,stroke-width:2px,color:#78350F

    class AuthPage,ChatTab,SchedTab,MemTab,CardComp ui
    class APIGateway,Orchestrator,AsyncWorker,MCPClientHost,RepoPkg be
    class RAGPack,SchedPack,MemPack mcp
    class RDBMS,VectorDB,CacheStore,LLMGateway,CampusSource infra
```

<div align="center"><b>图 3 《LeoBuddy》四层解耦整体软件体系架构包图</b></div>

<br/>

以下依次按核心包给出精化调整后的面向对象**设计类图**及架构逻辑说明：

### （1）`agentOrchestratorPkg`（智能体编排与会话宿主包）设计

该包位于后端服务核心，封装 LangGraph 有向状态机（`LeoBuddyGraph`）、上下文装配器（`ContextBuilder`）、MCP 客户端桥接器（`MCPClientBridge`）及后台隐式记忆提炼器（`ImplicitMemoryWorker`）。每当对话请求到达时，`ContextBuilder` 先从记忆仓储拉取该用户的核心画像与近期习惯拼入系统提示词，随后交由 `LeoBuddyGraph` 在推理节点与 `MCPClientBridge` 之间循环调用外部 MCP 工具，并通过 `SSEEventEmitter` 向前端实时输出增量字符、工具状态及记忆更新事件。设计类图如图 4 所示。

```mermaid
classDiagram
    class IMCPClient {
        <<interface>>
        +listTools() List~ToolSchema~
        +callTool(toolName, arguments) ToolResult
    }

    class MCPClientBridge {
        -String transportMode
        -String serverCommandOrUrl
        +connect() void
        +listTools() List~ToolSchema~
        +callTool(toolName, arguments) ToolResult
    }

    class ContextBuilder {
        +buildSystemPrompt(userId, relevantMemories) String
        +injectCurrentCampusTime() String
    }

    class LeoBuddyGraph {
        -StateGraph workflow
        -IMCPClient mcpClient
        -OpenAICompatClient llmClient
        +runStream(state) AsyncIterator~SSEEventFrame~
        -reasonNode(state) AgentGraphState
        -toolExecNode(state) AgentGraphState
        -shouldContinue(state) String
    }

    class ImplicitMemoryWorker {
        -IMCPClient mcpClient
        -OpenAICompatClient llmClient
        +scheduleExtraction(userId, userText, aiText) void
        -extractCandidateFacts(dialogue) List~MemoryCandidate~
    }

    class ChatService {
        +streamChat(userId, reqDTO) AsyncIterator~String~
    }

    IMCPClient <|.. MCPClientBridge : 实现
    ChatService --> ContextBuilder : 组装个性化上下文
    ChatService --> LeoBuddyGraph : 驱动ReAct流式推理
    ChatService ..> ImplicitMemoryWorker : 响应完毕异步触发
    LeoBuddyGraph --> IMCPClient : 动态发现与调用MCP工具
    ImplicitMemoryWorker --> IMCPClient : 调用记忆Upsert工具
```

<div align="center"><b>图 4 agentOrchestratorPkg 包的设计类图</b></div>

### （2）`ragSkillPack`（校园与私有双层知识库 MCP 工具包）设计

该包运行在独立的 `leobuddy-mcp-server` 内，面向宿主暴露标准化的知识入库、双层混合检索与多模态图片理解工具。内部通过 `IDocumentParser` 接口支持 PDF 与 Markdown/TXT 多格式文档解析，经 `SemanticChunker` 切分后由 `DualLayerVectorStore` 分别路由至 `public_campus_kb` 或带 `user_id` 过滤条件的 `user_private_kb` 集合，检索结果经阈值截断器组装为防幻觉 `CitationPayload`。设计类图如图 5 所示。

```mermaid
classDiagram
    class IDocumentParser {
        <<interface>>
        +parseFile(filePath) List~RawPageText~
    }

    class PdfMuParser {
        +parseFile(filePath) List~RawPageText~
    }

    class MarkdownTextParser {
        +parseFile(filePath) List~RawPageText~
    }

    class SemanticChunker {
        -Int chunkSize
        -Int chunkOverlap
        +splitPages(pages, docMeta) List~ChunkRecord~
    }

    class DualLayerVectorStore {
        -ChromaClient client
        -Float scoreThreshold
        +upsertPrivateChunks(userId, chunks) Int
        +hybridSearch(userId, queryVec, topK) List~CitationPayload~
        +deleteDocVectors(userId, docId) Boolean
    }

    class VisionImageAnalyzer {
        -OpenAICompatClient vlmClient
        +extractImageInfo(imagePath, question) String
    }

    class RAGMCPTools {
        +campusRagSearch(userId, query, includePrivate) Dict
        +ingestPersonalDocument(userId, docId, filePath) Dict
        +parseCampusImage(imagePath, userHint) Dict
    }

    IDocumentParser <|.. PdfMuParser : 实现
    IDocumentParser <|.. MarkdownTextParser : 实现
    RAGMCPTools --> IDocumentParser : 解析原始文档
    RAGMCPTools --> SemanticChunker : 语义分块
    RAGMCPTools --> DualLayerVectorStore : 向量存取与过滤
    RAGMCPTools --> VisionImageAnalyzer : 多模态识图
```

<div align="center"><b>图 5 ragSkillPack 包的设计类图</b></div>

### （3）`scheduleSkillPack`（双模课表与智能排程 MCP 工具包）设计

该包采用**策略与适配器模式（Strategy & Adapter Pattern）**设计 `ICampusDataSource` 接口，下挂 `HzauJwCookieSource`（在线教务解析）与 `LocalMockSnapshotSource`（本地华农标准快照），由 `CampusAdapter` 统一编排超时熔断与自动降级。排程核心由 `HZAUTimeTableMapper`（负责华农 1~12 节与具体钟点的精确换算）、`DDLContentExtractor` 与启发式偏好排程器 `PreferenceAwarePlanner` 协同完成。设计类图如图 6 所示。

```mermaid
classDiagram
    class ICampusDataSource {
        <<interface>>
        +fetchCourses(userId, credential) List~CourseDTO~
    }

    class HzauJwCookieSource {
        -Int timeoutSec
        +fetchCourses(userId, cookieStr) List~CourseDTO~
    }

    class LocalMockSnapshotSource {
        -String snapshotJsonPath
        +fetchCourses(userId, presetKey) List~CourseDTO~
    }

    class CampusAdapter {
        -ICampusDataSource onlineSource
        -ICampusDataSource mockSource
        +syncTimetable(userId, mode, cookieStr) SyncCourseResult
    }

    class HZAUTimeTableMapper {
        +Map sectionClockMap
        +sectionToTimeRange(date, startSec, endSec) TimeWindow
        +findFreeWindows(weekCourses, existingBlocks, deadline) List~TimeWindow~
    }

    class PreferenceAwarePlanner {
        +scoreWindowByMemory(window, habitMemories) Float
        +allocateStudyBlocks(ddlTask, freeWindows, habitMemories) PlanProposalDTO
        +checkConflicts(courses, blocks) List~ConflictItem~
    }

    class ScheduleMCPTools {
        +syncHzauTimetable(userId, mode, cookie) Dict
        +extractDdlFromText(rawText, refTime) Dict
        +planStudySchedule(userId, taskJson, preferConfirm) Dict
    }

    ICampusDataSource <|.. HzauJwCookieSource : 实现
    ICampusDataSource <|.. LocalMockSnapshotSource : 实现
    CampusAdapter --> ICampusDataSource : 双模路由与失败降级
    ScheduleMCPTools --> CampusAdapter : 同步华农课表
    ScheduleMCPTools --> HZAUTimeTableMapper : 节次换算与空闲窗扫描
    ScheduleMCPTools --> PreferenceAwarePlanner : 偏好打分拆块与冲突检测
```

<div align="center"><b>图 6 scheduleSkillPack 包的设计类图</b></div>

### （4）`memorySkillPack`（显隐双通道长期记忆管理包）设计

该包负责维护关系型数据库 `memories` 表与 ChromaDB `user_memories_vec` 向量集合之间的双写强一致性。`MemoryDeduplicator` 在每次写入前计算候选事实向量，若与同分类已有记忆余弦相似度 ≥ `0.85` 或指向同一互斥属性（如年级、常去自习地点），则执行原位覆盖更新而非盲目追加，彻底解决长期对话后的上下文膨胀与前后矛盾问题。设计类图如图 7 所示。

```mermaid
classDiagram
    class MemoryDeduplicator {
        -Float mergeThreshold
        +checkDuplicateOrConflict(userId, category, newText) MatchDecision
    }

    class DualMemoryStore {
        -Session dbSession
        -ChromaCollection memCollection
        +insertMemory(userId, category, content, source) MemoryDTO
        +updateMemory(memoryId, content, category) MemoryDTO
        +physicalForget(userId, memoryId) Boolean
        +clearAllUserMemories(userId) Int
        +semanticRecall(userId, query, topK) List~MemoryDTO~
    }

    class MemoryMCPTools {
        +upsertUserMemory(userId, category, content, source) Dict
        +queryUserMemories(userId, query, category) Dict
        +deleteUserMemory(userId, memoryId) Dict
    }

    MemoryMCPTools --> MemoryDeduplicator : 写入前语义判重与消解
    MemoryMCPTools --> DualMemoryStore : 关系表与向量库事务双写
```

<div align="center"><b>图 7 memorySkillPack 包的设计类图</b></div>

---

## 2.3 模块设计

系统各主要构件的功能边界、对外接口及团队职责映射概述如下：

1. **Flutter 跨端表现层模块群（`frontend/lib/`，一套代码输出 Web / Android / iOS）**
   - `core/adaptive_shell.dart`：响应式多端导航壳层，基于 `LayoutBuilder` 检测屏幕宽度——Web 桌面宽屏（`>= 840px`）自动渲染左侧 `NavigationRail` 侧边栏，手机窄屏及 Android/iOS 原生端自动切换底部 `NavigationBar`。
   - `screens/login_demo_screen.dart`（`LoginDemoView`）：提供学号登录表单及“华农信科院大三 Demo 账号”一键初始化进入能力，通过 `shared_preferences` 跨端持久化 JWT 令牌。
   - `screens/chat_workspace_screen.dart`（`ChatWorkspaceView`）：负责多会话列表管理、基于 `http.Client` `ByteStream` 逐行解析 SSE 流式帧、使用 `flutter_markdown` 渲染回答正文，并混排 `ToolCallStatusCard`、`CitationPopover` 与 `PlanPreviewCard` 自定义原生 Widget。
   - `screens/schedule_board_screen.dart`（`ScheduleBoardView`）：渲染华农 7×12 节标准周课表矩阵，区分实心块（固定课程）与虚线高亮块（AI 排程自习时段），集成按截止时间排序的 DDL 清单与双模课表同步弹窗。
   - `screens/memory_hub_screen.dart`（`MemoryHubView`）：提供“基础画像 / 学习习惯 / 近期目标”三维 `SegmentedButton` 筛选、搜索过滤、新增弹窗、行内编辑与物理遗忘二次确认对话框。
2. **后端智能体宿主模块群（`backend/app/`）**
   - `api/`：基于 FastAPI 暴露 `/api/auth`、`/api/chat`、`/api/schedule`、`/api/memories`、`/api/kb` 五组路由，统一处理 JWT 鉴权依赖注入与全局异常格式化。
   - `agent/`：维护 LangGraph ReAct 工作流状态机，负责对话前自动调用记忆召回注入 System Prompt，对话后将文本投递给 `ImplicitMemoryWorker` 后台协程。
   - `mcp_client/`：管理与 `leobuddy-mcp-server` 的连接池，把 MCP Server 返回的 JSON Schema 自动转换为 OpenAI Function Calling `tools` 参数格式。
   - `db/`：封装 SQLAlchemy 数据模型与 `MemoryTTLCache / Redis` 双模缓存适配器。
3. **MCP 工具库服务模块群（`mcp_server/`）**
   - `tools/rag_tools.py`：暴露 `campus_rag_search`、`ingest_personal_document`、`parse_campus_image` 三个标准 MCP 工具，内置华农公共校规初始化脚本。
   - `tools/schedule_tools.py`：暴露 `sync_hzau_timetable`、`extract_ddl_from_text`、`plan_study_schedule` 三个标准 MCP 工具，封装 `CampusAdapter` 与华农 1~12 节钟点映射规则。
   - `tools/memory_tools.py`：暴露 `upsert_user_memory`、`query_user_memories`、`delete_user_memory` 三个标准 MCP 工具。

为确保四人团队在黑客松期间零代码冲突并行开发，仓库顶层目录与人员职责所有权映射如表 1 所示。

<div align="center"><b>表 1 四人敏捷团队代码目录与模块所有权映射表</b></div>

| 团队角色 | 负责顶层目录 | 核心产出构件 | 联调契约边界 |
| :--- | :--- | :--- | :--- |
| **前端工程师（1人）** | `frontend/` | Flutter（Web + Android + iOS）三大 Tab 视图、自适应导航壳层、`ByteStream` SSE 流式组件 | 依据 3.3.2 节 REST & SSE 路由表对接后端 |
| **后端工程师（1人）** | `backend/` | FastAPI 路由、JWT/Demo 鉴权、LangGraph 编排器、`MCPClientBridge`、异步记忆协程 | 对上提供 REST/SSE，对下通过 MCP 调用工具库 |
| **工具库工程师（1人）** | `mcp_server/` & `data/mock/` | FastMCP 服务端、双层 ChromaDB 管道、`CampusAdapter`、智能排程算法、校本预置语料 | 依据 3.3.2 节 MCP Tool Schema 表独立开发自测 |
| **测试与路演工程师（1人）** | `tests/` & `docs/` | MCP 工具单元测试、API 集成测试脚本、Demo 演示测试数据集、路演 PPT 与验收核对 | 依据第 6 章集成测试用例与 SRS 验收表验证 |

---

# 3 接口设计

## 3.1 用户接口

### 整体界面风格与页面序列关系

本系统客户端遵循 Google Material 3 与清爽现代的校园效率工具设计语言：主色调采用**“狮山暖阳橙（`#F97316`）”**搭配**“华农新芽绿（`#10B981`）”**，中性底色采用浅灰白（`#F8FAFC`），卡片圆角统一 `12px`；工程内置开源中文字体配置以保障 Flutter Web（CanvasKit/Wasm）与移动端渲染清晰统一，并支持桌面宽屏与手机竖屏自动断点布局切换。各界面之间的导航跳转与状态转换关系如图 8 所示。

```mermaid
stateDiagram-v2
    [*] --> LoginDemoView : 未登录访问
    LoginDemoView --> ChatWorkspaceView : 学号登录成功 / 一键加载华农Demo角色

    state "LeoBuddy 主工作台 (顶部/底部三Tab导航栏)" as MainApp {
        ChatWorkspaceView : 💬 Tab1 AI对话助手页
        ScheduleBoardView : 📅 Tab2 课表与日程中心页
        MemoryHubView : 🧠 Tab3 个人记忆中心页

        ChatWorkspaceView --> ScheduleBoardView : 点击排程卡片“前往日历查看” / 切换Tab
        ScheduleBoardView --> ChatWorkspaceView : 点击“让AI帮我排程” / 切换Tab
        ChatWorkspaceView --> MemoryHubView : 点击“✨已更新记忆”微胶囊 / 切换Tab
        MemoryHubView --> ChatWorkspaceView : 切换Tab返回对话
        ScheduleBoardView --> MemoryHubView : 切换Tab调整作息偏好
    }

    MainApp --> LoginDemoView : 点击退出登录 / 切换体验账号
```

<div align="center"><b>图 8 用户界面序列与导航状态转换图</b></div>

<br/>

以下严格按照《软件需求规格说明书》第 6.1 节的次序，给出四个核心界面的具体原型布局设计与交互处理规则：

### 3.1.1 登录与 Demo 角色体验界面设计

```text
+----------------------------------------------------------------------------------+
|                                                                                  |
|                         🦁 LeoBuddy · 狮搭个人校园智能体                          |
|                    懂狮山规则 · 懂你的习惯 · 替你规划每一周                        |
|                                                                                  |
|                 +----------------------------------------------+                 |
|                 |  学号登录                                    |                 |
|                 |  [ 请输入华农学号，如 2024317220001        ] |                 |
|                 |  [ 请输入登录密码 ••••••••                 ] |                 |
|                 |                                              |                 |
|                 |  [            登 录 进入工作台             ] |                 |
|                 |  ------------------ 或 --------------------  |                 |
|                 |  ⚡ 黑客松评委/免密极速体验通道：             |                 |
|                 |  [ 🎓 一键加载：信科院软工24级 Demo 学生   ] |                 |
|                 |    (已预置本学期课表、培养方案与3条初始记忆)  |                 |
|                 +----------------------------------------------+                 |
|                                                                                  |
|                     坐标：武汉市洪山区狮子山街 1 号 · 本地安全存储                |
+----------------------------------------------------------------------------------+
```
<div align="center"><b>图 9 登录与 Demo 角色体验界面线框原型图</b></div>

- **操作与处理规则**：
  1. 学号输入框校验 10~15 位数字或字母组合，密码不少于 6 位；校验不通过时输入框底部即时显示红字提示；
  2. 点击**“一键加载 Demo 学生”**按钮时，后端自动检查或初始化演示账号及其预置华农课表与记忆快照，直接签发 JWT 并跳转进入 `Tab 1 AI 对话助手页`，全程耗时不超过 500ms。

---

### 3.1.2 AI 对话助手界面设计（Tab 1）

```text
+----------------------------------------------------------------------------------+
| 🦁 LeoBuddy   [💬 AI对话助手*]   [📅 课表与日程中心]   [🧠 个人记忆中心(5)]  👤信科院24级 |
+------------------+---------------------------------------------------------------+
| [+ 新建对话]     |  👤 我：                                                      |
|                  |  华农本科生缓考怎么申请？另外帮我把下面群通知排进这周课表：     |
| 历史会话         |  "【软件工程】周日22:00前交需求与概要设计文档，预计耗时4小时"   |
| • 缓考政策与排程*|  -----------------------------------------------------------  |
| • 软工培养方案核对|  🦁 LeoBuddy：                                                |
| • 六级备考计划   |  [⚙️ 已调用 MCP: campus_rag_search | extract_ddl | plan_sched]|
|                  |                                                               |
| ---------------- |  1. **缓考申请流程**：根据校规，因病或特殊原因无法参加考试，需  |
| 📚 私有知识库(1) |     在考前通过教务系统提交申请并附校医院诊断证明，经学院教学    |
| 📄 软工24级方案  |     副院长审批后生效。                                        |
|    .pdf [已就绪] |     [📖 引用来源：《华中农业大学本科生手册》学籍管理第28条 v] |
| [+ 上传PDF/MD]   |                                                               |
|                  |  2. **已为您生成专属排程预览**（结合记忆：避开早八后，选三综）：|
|                  |  +---------------------------------------------------------+  |
|                  |  | 📌 待办：提交软工需求与概要设计 | 截止：周日 22:00 [高优]|  |
|                  |  | • 周四 19:00-21:00 (9-10节空闲) 📍第三综合楼 - 写需求规格|  |
|                  |  | • 周六 19:00-21:00 (晚间空闲)   📍第三综合楼 - 写概要设计|  |
|                  |  |                      [✅ 一键采纳写入课表]  [✏️ 微调时段]|  |
|                  |  +---------------------------------------------------------+  |
|                  |                                    [✨ 已更新1条近期目标记忆 >]|
|                  +---------------------------------------------------------------+
|                  | [🖼️传通知图] [📄传文档] [ 输入问题、粘贴群通知或说"记住..." ] [发送]|
+------------------+---------------------------------------------------------------+
```
<div align="center"><b>图 10 AI 对话助手界面（Tab 1）线框原型图</b></div>

- **操作与处理规则**：
  1. 左侧栏集成会话列表与“私有知识库文档管理区”，点击 `[+ 上传PDF/MD]` 选择本地文档后展示切片进度条；
  2. 流式生成期间，`[⚙️ 已调用 MCP...]` 折叠条动态展示当前正在调用的 MCP 工具名及耗时，点击可展开查看工具入参与返回摘要（便于路演直观展示 Agent 推理透明性）；
  3. 点击 `[📖 引用来源]` 胶囊展开悬浮卡片显示政策原文段落；点击 `[✅ 一键采纳写入课表]` 调用排程确认接口并将按钮置为“已写入日历（点击查看）”；点击右下角 `[✨ 已更新记忆]` 胶囊直接平滑跳转至 `Tab 3 个人记忆中心`。

---

### 3.1.3 课表与日程中心界面设计（Tab 2）

```text
+----------------------------------------------------------------------------------+
| 🦁 LeoBuddy   [💬 AI对话助手]   [📅 课表与日程中心*]   [🧠 个人记忆中心(5)]  👤信科院24级 |
+----------------------------------------------------+-----------------------------+
| [<] 第 14 教学周 (2026.12.01-12.07) [>] [🔄双模同步]| 🚨 待办 DDL 倒计时看板 [+新增]|
|-------+--------+--------+--------+--------+--------+-----------------------------|
| 节次  | 周一   | 周二   | 周三   | 周四   | 周五   | 🔴 [高优] 软工需求与概要设计 |
|-------+--------+--------+--------+--------+--------+    截止：周日 22:00 (剩32h) |
| 1-2节 | 高等   |        | 软件   | 计算机 |        |    状态：已排入2个自习块    |
| 08:00 | 数学   |        | 工程   | 网络   |        |    [✓ 标记完成]  [🤖重排]   |
|-------+--------+--------+--------+--------+--------+-----------------------------|
| 3-4节 |        | 大学   | 数据   |        | 操作系统| 🟡 [常规] 数据库实验报告四   |
| 10:05 |        | 英语   | 库原理 |        | @逸夫楼|    截止：下周二 18:00       |
|-------+--------+--------+--------+--------+--------+    状态：待排程             |
| 5-6节 |        | 体育   | 概率论 | [🤖AI排]|        |    [⚡ AI一键排入空闲课表]  |
| 14:00 |        |        | @二综  | 软工子块|        |-----------------------------|
|-------+--------+--------+--------+--------+--------+ 💡 排程冲突检测：            |
| 9-10节|        | [🤖AI排]| 社团  | [🤖AI排]|        | ✅ 本周所有自习块与固定课程  |
| 19:00 |        | 数据库 | 例会(记)| 软工文档|        |    及记忆禁忌时段 0 冲突！   |
|       |        | @三综  |        | @三综  |        |                             |
+-------+--------+--------+--------+--------+--------+-----------------------------+
```
<div align="center"><b>图 11 课表与日程中心界面（Tab 2）线框原型图</b></div>

- **操作与处理规则**：
  1. 点击 `[🔄双模同步]` 弹出模态框，提供“华农教务 Cookie 在线同步”与“一键加载华农标准课表快照（Mock）”两个单选页签；若在线同步超时失败，弹窗内一键切换至快照模式；
  2. 周课表网格严格划分为上午（1-4节）、下午（5-8节）、晚上（9-12节）：蓝色实心卡片表示固定课程，绿色虚线边框卡片 `[🤖AI排]` 表示智能体规划的自习时间块，灰色斜纹块表示从个人记忆读取的固定规避时段（如周三晚社团例会）；
  3. 右侧 DDL 看板对距截止不足 48 小时的未完成任务标记红色呼吸灯预警；点击 `[⚡ AI一键排入空闲课表]` 直接为该任务计算并生成时间块。

---

### 3.1.4 个人记忆中心界面设计（Tab 3）

```text
+----------------------------------------------------------------------------------+
| 🦁 LeoBuddy   [💬 AI对话助手]   [📅 课表与日程中心]   [🧠 个人记忆中心*]     👤信科院24级 |
+----------------------------------------------------------------------------------+
| 分类筛选: [全部(5)*]  [🎓 基础画像(2)]  [⏰ 学习习惯(2)]  [🎯 近期目标(1)]        |
| 搜索记忆: [ 🔍 输入关键词过滤记忆...          ]     [+ 手动新增记忆] [🗑️ 清空全部]|
+----------------------------------------------------------------------------------+
| +--------------------------------------+  +------------------------------------+ |
| | 🎓 基础画像          [对话隐式提取]  |  | ⏰ 学习习惯        [对话显式指令]  | |
| | "华中农业大学信息学院软件工程专业     |  | "不喜欢早八下课后紧接着排自习，    | |
| |  2024级本科生"                       |  |  习惯晚上19:00后去第三综合楼自习"  | |
| | 更新于: 2026-12-06 13:20             |  | 更新于: 2026-12-06 13:45           | |
| |                    [✏️编辑] [🗑️遗忘] |  |                  [✏️编辑] [🗑️遗忘] | |
| +--------------------------------------+  +------------------------------------+ |
|                                                                                  |
| +--------------------------------------+  +------------------------------------+ |
| | ⏰ 学习习惯          [手动新增录入]  |  | 🎯 近期目标        [对话隐式提取]  | |
| | "周三晚上19:00-21:00固定有社团例会， |  | "正在参加校园黑客松，冲刺完成个人   | |
| |  不可安排学习待办任务"               |  |  智能体项目开发与路演答辩"         | |
| | 更新于: 2026-12-06 13:50             |  | 更新于: 2026-12-06 13:55           | |
| |                    [✏️编辑] [🗑️遗忘] |  |                  [✏️编辑] [🗑️遗忘] | |
| +--------------------------------------+  +------------------------------------+ |
+----------------------------------------------------------------------------------+
```
<div align="center"><b>图 12 个人记忆中心界面（Tab 3）线框原型图</b></div>

- **操作与处理规则**：
  1. 每张记忆卡片明确标注分类徽章与来源标签（`对话隐式提取` / `对话显式指令` / `手动新增录入`），增强用户对 AI 认知边界的掌控感；
  2. 点击 `[✏️编辑]` 卡片切换为行内文本输入框与分类下拉框，失焦或点击保存后同步刷新关系库与 ChromaDB 向量切片；
  3. 点击单条 `[🗑️遗忘]` 或右上角 `[🗑️ 清空全部]`（强制弹出二次确认框）后，服务端同步移除 SQL 行记录与向量记录，确保后续对话彻底遗忘该信息。

---

## 3.2 外部接口

1. **OpenAI 兼容大模型与多模态服务接口**
   - **连接与通信方式**：通过 HTTPS 协议、`Authorization: Bearer <API_KEY>` 鉴权，数据格式遵循标准 OpenAI RESTful JSON 规范（兼容云端 DeepSeek / Qwen / OpenAI 端点及本地 `http://localhost:11434/v1` Ollama 端点）。
   - **调用端点**：`/v1/chat/completions`（流式文本生成、Tool Calling 推理、Vision base64/URL 图像理解）及 `/v1/embeddings`（文档块与记忆文本向量化，默认输出 1024 维浮点数组）。
2. **华农教务系统与本地快照外部数据接口**
   - **在线连接方式**：`HzauJwCookieSource` 通过 HTTPS GET/POST 携带用户临时授权的 `Cookie` 请求头访问教务课表查询页，响应格式为 HTML 表格或教务 JSON，超时阈值严格设为 `5000ms`。
   - **离线快照接口**：`LocalMockSnapshotSource` 读取本地 UTF-8 JSON 文件 `./data/mock/hzau_demo_snapshot.json`，保证无外网环境稳定供给符合华农作息结构的标准课程数组。
3. **客户端跨平台文件与多媒体采集接口**
   - Flutter 客户端统一通过跨端插件 `file_picker`（强制开启 `withData: true` 直接获取内存字节数组 `Uint8List`，不调用 `dart:io` 本地路径）及 `image_picker` 唤起桌面文件选择器或 Android/iOS 原生相册与相机，封装为 `MultipartFile.fromBytes` 通过 `multipart/form-data` 上传至后端。

---

## 3.3 内部接口

### 3.3.1 内部模块间关系

系统内部跨进程与跨模块调用关系遵循严格的单向依赖与契约隔离原则：
1. **Flutter 跨端视图组件**仅通过统一封装的 `ApiClient`（`Dio` 处理常规 REST 请求 + `http.Client().send()` 监听 `ByteStream` 解析 SSE 流）访问后端接口，不直接触碰数据库或大模型密钥；
2. **后端路由层（`apiRoutersPkg`）**对于确定性的 CRUD 请求（如查询周课表、手动编辑记忆、获取历史会话）直接调用 `repositoriesPkg` 或转发对应 MCP 工具；对于自然语言对话与多源智能编排请求，统一交由 `LeoBuddyGraph` 编排器处理；
3. **`LeoBuddyGraph` 与 `ImplicitMemoryWorker`** 均不直接耦合 ChromaDB 或教务解析细节，而是统一通过 `MCPClientBridge` 基于 JSON-RPC 2.0 协议调用 `leobuddy-mcp-server` 暴露的 9 个标准工具接口。内部模块跨层调用关系如图 13 所示。

```mermaid
flowchart LR
    subgraph FE["前端视图层"]
        V_Chat["ChatWorkspaceView"]
        V_Sched["ScheduleBoardView"]
        V_Mem["MemoryHubView"]
    end

    subgraph BE["后端宿主层 (FastAPI)"]
        R_API["REST / SSE Routers"]
        G_Agent["LeoBuddyGraph"]
        W_Async["ImplicitMemoryWorker"]
        B_MCP["MCPClientBridge"]
        Repo["SQLAlchemy Repositories"]
    end

    subgraph MCP["MCP 工具服务层 (FastMCP)"]
        T_RAG["ragSkillPack (3 Tools)"]
        T_Sched["scheduleSkillPack (3 Tools)"]
        T_Mem["memorySkillPack (3 Tools)"]
    end

    V_Chat --> R_API
    V_Sched --> R_API
    V_Mem --> R_API
    R_API --> G_Agent
    R_API --> Repo
    G_Agent --> B_MCP
    G_Agent -.-> W_Async
    W_Async --> B_MCP
    B_MCP --> T_RAG
    B_MCP --> T_Sched
    B_MCP --> T_Mem
```

<div align="center"><b>图 13 内部模块间调用与依赖关系图</b></div>

---

### 3.3.2 接口数据描述

#### 一、后端与工具库之间的 MCP 工具协议接口（`MCPClientBridge` ↔ `FastMCP Server`）

<div align="center"><b>表 2 ragSkillPack 包 MCP 工具接口定义表</b></div>

| MCP 工具名称 | 接口含义 | 调用者 | 参数名称与类型（JSON Schema） | 默认参数值 | 返回 JSON 结构说明 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `campus_rag_search` | 混合检索华农公共校规库与用户私有文档库 | `LeoBuddyGraph` | `{user_id: int, query: str, include_private: bool, top_k: int}` | `include_private=true, top_k=4` | `{low_confidence: bool, citations: [{doc_title, page_or_sec, score, snippet}]}` |
| `ingest_personal_document` | 解析用户上传的 PDF/MD 并向量化入私有库 | `kbRouter` / `LeoBuddyGraph` | `{user_id: int, doc_id: str, file_path: str, doc_name: str}` | - | `{status: "READY", chunk_count: int, message: str}` |
| `parse_campus_image` | 调用视觉模型提取通知海报/表格截图文本 | `LeoBuddyGraph` | `{image_path: str, user_hint: str}` | `user_hint="提取图中通知时间、课程与关键要求"` | `{extracted_text: str, confidence: str}` |

<br/>

<div align="center"><b>表 3 scheduleSkillPack 包 MCP 工具接口定义表</b></div>

| MCP 工具名称 | 接口含义 | 调用者 | 参数名称与类型（JSON Schema） | 默认参数值 | 返回 JSON 结构说明 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `sync_hzau_timetable` | 双模同步华农 1~12 节周课表（含失败降级） | `scheduleRouter` / `LeoBuddyGraph` | `{user_id: int, mode: str, semester: str, cookie_str: str}` | `mode="MOCK", semester="2026-2027-1", cookie_str=""` | `{used_mode: str, fallback_triggered: bool, courses: [CourseDTO]}` |
| `extract_ddl_from_text` | 从自然语言或群通知长文本抽取结构化 DDL | `LeoBuddyGraph` | `{raw_text: str, current_iso_time: str}` | `current_iso_time=当前东八区时间` | `{valid: bool, tasks: [{title, course_name, deadline, estimated_minutes, priority}]}` |
| `plan_study_schedule` | 结合课表空档与记忆偏好拆解生成排程时间块 | `LeoBuddyGraph` / `scheduleRouter` | `{user_id: int, task_info: dict, week_courses: list, habit_memories: list}` | `habit_memories=[]` | `{plan_id: str, conflict_warning: bool, blocks: [{sub_title, start_time, end_time, suggested_location, plan_reason}]}` |

<br/>

<div align="center"><b>表 4 memorySkillPack 包 MCP 工具接口定义表</b></div>

| MCP 工具名称 | 接口含义 | 调用者 | 参数名称与类型（JSON Schema） | 默认参数值 | 返回 JSON 结构说明 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `upsert_user_memory` | 语义判重合并并双写单条个人长期记忆 | `LeoBuddyGraph` / `ImplicitMemoryWorker` / `memoryRouter` | `{user_id: int, category: str, content: str, source_type: str}` | `category="HABIT", source_type="EXPLICIT"` | `{action: "INSERTED"\|"MERGED", memory: MemoryDTO}` |
| `query_user_memories` | 按语义相关性或三维分类检索用户个人记忆 | `ContextBuilder` / `LeoBuddyGraph` | `{user_id: int, query: str, category: str, top_k: int}` | `query="", category="ALL", top_k=6` | `{memories: [MemoryDTO]}` |
| `delete_user_memory` | 物理删除单条或全部记忆（同步清除向量） | `memoryRouter` | `{user_id: int, memory_id: int, clear_all: bool}` | `clear_all=false` | `{deleted_count: int, success: bool}` |

---

#### 二、前后端 HTTP RESTful 与 SSE 流式接口（`leobuddy_app (Flutter)` ↔ `leobuddy-backend`）

<div align="center"><b>表 5 用户认证与 Demo 角色体验接口表</b></div>

| 路由路径 | HTTP 方法 | 参数名称 | 参数类型 | 接口说明 | 默认值 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `/api/auth/login` | `POST` | `student_no, password` | `JSON` | 学号密码校验并签发 JWT 访问令牌 | - |
| `/api/auth/demo-login` | `POST` | `preset_role` | `JSON` | 一键加载华农信科院大三 Demo 体验角色并初始化预置课表与记忆 | `"cs_junior_2024"` |
| `/api/auth/me` | `GET` | `Authorization` | `Header` | 获取当前登录学生基础信息与记忆/文档统计数 | 当前登录用户 |

<br/>

<div align="center"><b>表 6 AI 对话流式交互与知识库上传接口表</b></div>

| 路由路径 | HTTP 方法 | 参数名称 | 参数类型 | 接口说明 | 默认值 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `/api/chat/stream` | `POST` | `session_id, prompt, image_id` | `JSON` | 发起智能体流式对话，返回 `text/event-stream`（事件帧含 `token`、`tool_call`、`citations`、`plan_preview`、`memory_updated`） | `image_id=null` |
| `/api/chat/sessions` | `GET` | `limit` | `Query(int)` | 获取当前用户的历史对话会话列表 | `limit=20` |
| `/api/kb/upload` | `POST` | `file` | `FormData` | 上传个人培养方案或大纲（PDF/MD/TXT，≤20MB）并触发向量入库 | - |
| `/api/kb/documents` | `GET` | - | - | 查询当前用户已上传的私有文档列表及切片状态 | - |
| `/api/chat/upload-image` | `POST` | `image` | `FormData` | 上传通知海报或课表截图（PNG/JPG/WEBP，≤10MB），返回 `image_id` | - |

<br/>

<div align="center"><b>表 7 课表同步与 DDL 智能排程管理接口表</b></div>

| 路由路径 | HTTP 方法 | 参数名称 | 参数类型 | 接口说明 | 默认值 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `/api/schedule/weekly` | `GET` | `week_no` | `Query(int)` | 获取指定教学周的 7×12 节课程列表与已确认的 AI 自习时间块 | 当前校历周（如 `14`） |
| `/api/schedule/sync` | `POST` | `mode, cookie_str` | `JSON` | 触发双模课表同步（`COOKIE` 在线抓取或 `MOCK` 标准快照导入） | `mode="MOCK"` |
| `/api/schedule/tasks` | `GET` | `status` | `Query(str)` | 获取按紧急度与截止时间排序的 DDL 待办清单 | `"ALL"` |
| `/api/schedule/tasks` | `POST` | `title, course_name, deadline, estimated_minutes, priority` | `JSON` | 手动新增单条 DDL 待办任务 | `priority="MEDIUM", estimated_minutes=60` |
| `/api/schedule/plan/confirm` | `POST` | `plan_id, task_data, blocks` | `JSON` | 确认采纳 AI 生成的排程方案，事务写入待办与学习时间块 | - |
| `/api/schedule/tasks/{task_id}/status` | `PATCH` | `status` | `JSON` | 切换 DDL 任务状态（如标记 `DONE` 已完成） | `"DONE"` |

<br/>

<div align="center"><b>表 8 个人长期记忆中心 CRUD 接口表</b></div>

| 路由路径 | HTTP 方法 | 参数名称 | 参数类型 | 接口说明 | 默认值 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `/api/memories` | `GET` | `category, keyword` | `Query(str)` | 按三维分类与关键词查询当前用户的个人记忆卡片列表 | `category="ALL", keyword=""` |
| `/api/memories` | `POST` | `category, content` | `JSON` | 手动新增一条个人记忆（内部调用 MCP 双写关系表与向量库） | `category="HABIT"` |
| `/api/memories/{memory_id}` | `PUT` | `category, content` | `JSON` | 编辑修正指定个人记忆的文本或分类并刷新向量 | - |
| `/api/memories/{memory_id}` | `DELETE` | `memory_id` | `Path(int)` | 一键物理遗忘指定单条记忆 | - |
| `/api/memories/clear-all` | `DELETE` | `confirm` | `Query(bool)` | 二次确认后物理清空当前用户的全部个人记忆与向量记录 | `confirm=false` |

---

#### 三、数据库与向量存储操作接口（数据访问层）

<div align="center"><b>表 9 知识库与对话模块数据访问接口表</b></div>

| 操作类型 | 数据接口名 | 核心字段与类型 | 功能说明 |
| :--- | :--- | :--- | :--- |
| `INSERT` | `repo_insert_kb_doc` | `{doc_id: str, user_id: int, doc_name: str, file_hash: str, chunk_count: int, status: str}` | 登记上传的私有知识文档或公共校规文档元数据 |
| `VECTOR_UPSERT` | `chroma_upsert_chunks` | `{collection: str, ids: list, embeddings: list, documents: list, metadatas: list}` | 批量写入文本切片及其 `{user_id, doc_title, page_no}` 元数据至 ChromaDB |
| `VECTOR_QUERY` | `chroma_query_hybrid` | `{user_id: int, query_embedding: list, top_k: int, min_score: float}` | 联合检索 `public_campus_kb` 与 `where={"user_id": user_id}` 的私有切片 |
| `INSERT` | `repo_append_message` | `{session_id: str, role: str, content: str, citations_json: json}` | 保存用户提问、智能体回答及溯源引用记录 |

<br/>

<div align="center"><b>表 10 课表与 DDL 排程模块数据访问接口表</b></div>

| 操作类型 | 数据接口名 | 核心字段与类型 | 功能说明 |
| :--- | :--- | :--- | :--- |
| `UPSERT` | `repo_replace_semester_courses` | `{user_id: int, semester: str, courses: List[CourseItem]}` | 事务替换更新用户当前学期的同步课程表 |
| `SELECT` | `repo_get_week_courses` | `{user_id: int, week_no: int}` | 查询满足 `start_week <= week_no <= end_week` 且匹配单双周的本周课程 |
| `INSERT` | `repo_save_ddl_with_blocks` | `{user_id: int, task: DDLTask, blocks: List[StudyTimeBlock]}` | 原子事务保存确认采纳的 DDL 任务及拆解出的多个自习时间块 |
| `UPDATE` | `repo_update_task_status` | `{task_id: int, user_id: int, new_status: str}` | 更新 DDL 任务完成状态并级联更新下属时间块状态 |

<br/>

<div align="center"><b>表 11 个人长期记忆模块双写数据访问接口表</b></div>

| 操作类型 | 数据接口名 | 核心字段与类型 | 功能说明 |
| :--- | :--- | :--- | :--- |
| `INSERT/UPDATE` | `store_upsert_memory_dual` | `{user_id: int, category: str, content: str, source_type: str, vector_id: str}` | 同步写入或更新关系表 `memories` 与 ChromaDB `user_memories_vec` |
| `SELECT` | `repo_filter_memories` | `{user_id: int, category: str, keyword: str}` | 按分类与模糊关键词查询记忆列表，按 `updated_at DESC` 排序 |
| `DELETE` | `store_forget_memory_dual` | `{user_id: int, memory_id: int, vector_id: str}` | 事务删除关系表记录并调用 `mem_collection.delete(ids=[vector_id])` 彻底擦除 |

---

#### 四、外部依赖客户端封装接口

<div align="center"><b>表 12 外部依赖封装接口参数表</b></div>

| 接口类名与方法 | 接口说明 | 参数名称 | 类型 | 参数含义 | 默认值 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `OpenAICompatClient.chat_stream` | 调用文本/推理大模型流式对话与工具决策 | `messages, tools, temperature` | `List, List, Float` | 对话上下文、MCP 转换后的工具定义、采样温度 | `temperature=0.2` |
| `OpenAICompatClient.vision_analyze` | 调用多模态模型解析图片 | `image_base64, prompt` | `String, String` | Base64 编码图片及解析指令 | - |
| `OpenAICompatClient.embed_texts` | 批量计算文本语义向量 | `texts` | `List[String]` | 待向量化的切片或查询语句列表 | - |
| `HzauJwCookieSource.fetch_courses` | 在线拉取华农教务课表 | `cookie_str, timeout` | `String, Float` | 教务会话 Cookie、超时秒数 | `timeout=5.0` |

---

# 4 数据设计

## 4.1 数据结构

系统在运行期流转的核心内存数据对象结构定义如表 13 所示。

<div align="center"><b>表 13 核心运行时内存数据结构定义表</b></div>

| 数据对象名称 | 字段名称 | 字段类型 | 说明 |
| :--- | :--- | :--- | :--- |
| **`AgentGraphState`**<br/>（LangGraph 状态对象） | `user_id` | `int` | 当前会话归属的用户唯一 ID |
| | `session_id` | `str` | 当前对话会话 UUID |
| | `messages` | `List[BaseMessage]` | 包含用户消息、AI 推理及 MCP 工具返回的消息栈 |
| | `recalled_memories` | `List[MemoryDTO]` | 对话开始前召回注入的个人画像与习惯列表 |
| | `citations` | `List[CitationPayload]` | 本轮检索收集到的政策/私有文档溯源列表 |
| | `plan_proposal` | `Optional[PlanProposalDTO]` | 本轮若生成排程，挂载待前端渲染的排程预览草稿 |
| **`SSEEventFrame`**<br/>（流式推送协议帧） | `event` | `Literal["token","tool_call","citations","plan_preview","memory_updated","done","error"]` | SSE 事件帧类型标识 |
| | `data` | `Dict[str, Any]` | 序列化为 JSON 字符串的事件负载数据 |
| **`TimeWindow`**<br/>（课表空闲时间窗） | `date_str` | `str` | 日期（如 `"2026-12-10"`） |
| | `start_dt` / `end_dt` | `datetime` | 空闲时段起止精确时间 |
| | `preference_score` | `float` | 依据用户记忆偏好计算的时段推荐分值（`0.0 ~ 100.0`） |
| | `matched_location` | `str` | 匹配到的偏好自习地点（默认 `"图书馆/综合楼"`） |

---

## 4.2 文件和数据库结构

### （1）外部静态文件与向量集合结构

系统使用的外部静态配置文件与 ChromaDB 向量集合逻辑记录结构如表 14 所示。

<div align="center"><b>表 14 外部文件与 ChromaDB 向量集合逻辑结构表</b></div>

| 文件 / 向量集合名称 | 存储路径 / 引擎 | 逻辑记录结构说明 |
| :--- | :--- | :--- |
| `hzau_demo_snapshot.json` | `./data/mock/hzau_demo_snapshot.json` | 顶层包含 `section_timetable`（华农 1~12 节起止钟点字典）、`demo_courses`（预置信息学院核心课程列表）、`demo_memories`（初始偏好样例）。 |
| `public_campus_kb` | ChromaDB Collection | `id`: 切片UUID；`document`: 校规正文块；`metadata`: `{doc_title: str, chapter: str, source_type: "PUBLIC"}`。 |
| `user_private_kb` | ChromaDB Collection | `id`: 切片UUID；`document`: 个人培养方案正文块；`metadata`: `{user_id: int, doc_id: str, doc_title: str, page_no: int}`。 |
| `user_memories_vec` | ChromaDB Collection | `id`: `vector_id`；`document`: 规范化记忆描述文本；`metadata`: `{user_id: int, memory_id: int, category: str}`。 |

### （2）关系型数据库逻辑结构表

由《软件需求规格说明书》第 4.4 节概念 E-R 模型映射得到的关系型数据库（兼容 SQLite 3 与 MySQL 8.0）物理表结构如表 15 至表 20 所示。

<div align="center"><b>表 15 users（用户表）物理结构</b></div>

| 字段名称 | 物理类型 | 长度/格式 | 说明 | 索引与约束条件 |
| :--- | :--- | :--- | :--- | :--- |
| `user_id` | `INTEGER` | 自增整型 | 用户唯一标识 | `PRIMARY KEY AUTOINCREMENT` |
| `student_no` | `VARCHAR` | `20` | 华农学号 | `UNIQUE NOT NULL`, 唯一索引 `idx_user_sno` |
| `username` | `VARCHAR` | `50` | 用户显示昵称 | `NOT NULL` |
| `password_hash` | `VARCHAR` | `128` | Bcrypt 密码哈希 | `NOT NULL` |
| `college` | `VARCHAR` | `64` | 所属学院名称 | `NULL` |
| `major_grade` | `VARCHAR` | `64` | 专业与年级 | `NULL` |
| `is_demo` | `BOOLEAN` | 布尔型 | 是否黑客松预置体验账号 | `NOT NULL DEFAULT FALSE` |
| `created_at` | `DATETIME` | 时间戳 | 创建时间 | `NOT NULL DEFAULT CURRENT_TIMESTAMP` |

<br/>

<div align="center"><b>表 16 courses（华农周课表）物理结构</b></div>

| 字段名称 | 物理类型 | 长度/格式 | 说明 | 索引与约束条件 |
| :--- | :--- | :--- | :--- | :--- |
| `course_id` | `INTEGER` | 自增整型 | 课程记录唯一标识 | `PRIMARY KEY AUTOINCREMENT` |
| `user_id` | `INTEGER` | 整型 | 所属学生用户 ID | `NOT NULL`, `FOREIGN KEY(users.user_id)`, 复合索引 `idx_course_user_day` |
| `course_name` | `VARCHAR` | `100` | 课程名称 | `NOT NULL` |
| `teacher` | `VARCHAR` | `50` | 任课教师 | `NULL` |
| `location` | `VARCHAR` | `100` | 教学楼与教室（如“三综 A305”） | `NULL` |
| `day_of_week` | `INTEGER` | `1~7` | 星期几 | `NOT NULL CHECK(day_of_week BETWEEN 1 AND 7)` |
| `section_start` | `INTEGER` | `1~12` | 起始节次 | `NOT NULL CHECK(section_start >= 1)` |
| `section_end` | `INTEGER` | `1~12` | 结束节次 | `NOT NULL CHECK(section_end >= section_start AND section_end <= 12)` |
| `start_week` | `INTEGER` | `1~20` | 起始周次 | `NOT NULL DEFAULT 1` |
| `end_week` | `INTEGER` | `1~20` | 结束周次 | `NOT NULL DEFAULT 18` |
| `week_type` | `VARCHAR` | `10` | `ALL` / `ODD` / `EVEN` | `NOT NULL DEFAULT 'ALL'` |
| `semester` | `VARCHAR` | `20` | 学期标识 | `NOT NULL DEFAULT '2026-2027-1'` |

<br/>

<div align="center"><b>表 17 ddl_tasks（待办任务表）物理结构</b></div>

| 字段名称 | 物理类型 | 长度/格式 | 说明 | 索引与约束条件 |
| :--- | :--- | :--- | :--- | :--- |
| `task_id` | `INTEGER` | 自增整型 | 待办任务唯一标识 | `PRIMARY KEY AUTOINCREMENT` |
| `user_id` | `INTEGER` | 整型 | 所属用户 ID | `NOT NULL`, `FOREIGN KEY(users.user_id)`, 复合索引 `idx_ddl_user_deadline` |
| `title` | `VARCHAR` | `150` | 任务标题 | `NOT NULL` |
| `course_name` | `VARCHAR` | `100` | 关联课程名称 | `NULL` |
| `description` | `TEXT` | 长文本 | 原始通知内容或备注 | `NULL` |
| `deadline` | `DATETIME` | 时间戳 | 截止日期时间 | `NOT NULL` |
| `estimated_minutes` | `INTEGER` | 分钟数 | 预估总耗时 | `NOT NULL DEFAULT 60` |
| `priority` | `VARCHAR` | `16` | `HIGH` / `MEDIUM` / `LOW` | `NOT NULL DEFAULT 'MEDIUM'` |
| `status` | `VARCHAR` | `16` | `TODO` / `SCHEDULED` / `DONE` / `OVERDUE` | `NOT NULL DEFAULT 'TODO'` |
| `source_type` | `VARCHAR` | `20` | `CHAT_TEXT` / `IMAGE_OCR` / `MANUAL` | `NOT NULL DEFAULT 'CHAT_TEXT'` |
| `created_at` | `DATETIME` | 时间戳 | 创建时间 | `NOT NULL DEFAULT CURRENT_TIMESTAMP` |

<br/>

<div align="center"><b>表 18 study_time_blocks（智能排程自习时间块表）物理结构</b></div>

| 字段名称 | 物理类型 | 长度/格式 | 说明 | 索引与约束条件 |
| :--- | :--- | :--- | :--- | :--- |
| `block_id` | `INTEGER` | 自增整型 | 时间块唯一标识 | `PRIMARY KEY AUTOINCREMENT` |
| `task_id` | `INTEGER` | 整型 | 关联的父级 DDL 任务 | `NOT NULL`, `FOREIGN KEY(ddl_tasks.task_id) ON DELETE CASCADE` |
| `user_id` | `INTEGER` | 整型 | 所属用户 ID | `NOT NULL`, `FOREIGN KEY(users.user_id)`, 索引 `idx_block_user_time` |
| `sub_title` | `VARCHAR` | `150` | 子阶段任务名 | `NOT NULL` |
| `start_time` | `DATETIME` | 时间戳 | 计划开始时间 | `NOT NULL` |
| `end_time` | `DATETIME` | 时间戳 | 计划结束时间 | `NOT NULL` |
| `suggested_location` | `VARCHAR` | `64` | 推荐自习地点 | `NULL` |
| `plan_reason` | `VARCHAR` | `255` | 结合记忆生成的推荐理由 | `NULL` |
| `block_status` | `VARCHAR` | `16` | `CONFIRMED` / `COMPLETED` / `SKIPPED` | `NOT NULL DEFAULT 'CONFIRMED'` |

<br/>

<div align="center"><b>表 19 memories（个人长期记忆表）物理结构</b></div>

| 字段名称 | 物理类型 | 长度/格式 | 说明 | 索引与约束条件 |
| :--- | :--- | :--- | :--- | :--- |
| `memory_id` | `INTEGER` | 自增整型 | 记忆唯一标识 | `PRIMARY KEY AUTOINCREMENT` |
| `user_id` | `INTEGER` | 整型 | 所属用户 ID | `NOT NULL`, `FOREIGN KEY(users.user_id)`, 复合索引 `idx_mem_user_cat` |
| `category` | `VARCHAR` | `20` | `PROFILE` / `HABIT` / `GOAL` | `NOT NULL` |
| `content` | `VARCHAR` | `500` | 记忆事实文本（≤200汉字） | `NOT NULL` |
| `source_type` | `VARCHAR` | `20` | `EXPLICIT` / `IMPLICIT` / `MANUAL` | `NOT NULL` |
| `vector_id` | `VARCHAR` | `64` | 关联 ChromaDB 向量 UUID | `UNIQUE NOT NULL` |
| `updated_at` | `DATETIME` | 时间戳 | 最后更新时间 | `NOT NULL DEFAULT CURRENT_TIMESTAMP` |

<br/>

<div align="center"><b>表 20 kb_documents、chat_sessions 与 chat_messages 物理结构汇总表</b></div>

| 物理表名 | 主键字段 | 外键关联 | 核心业务字段与类型 | 索引设计 |
| :--- | :--- | :--- | :--- | :--- |
| `kb_documents` | `doc_id VARCHAR(36)` | `user_id -> users.user_id` (可空) | `doc_name VARCHAR(200)`, `file_path VARCHAR(255)`, `file_hash VARCHAR(64)`, `chunk_count INT`, `status VARCHAR(20)`, `created_at DATETIME` | `idx_kb_user_hash(user_id, file_hash)` |
| `chat_sessions` | `session_id VARCHAR(36)` | `user_id -> users.user_id` | `title VARCHAR(100)`, `updated_at DATETIME` | `idx_sess_user_updated(user_id, updated_at)` |
| `chat_messages` | `msg_id INTEGER` | `session_id -> chat_sessions.session_id` | `role VARCHAR(16)`, `content TEXT`, `image_path VARCHAR(255)`, `citations_json JSON`, `created_at DATETIME` | `idx_msg_session(session_id)` |

<br/>

系统数据库逻辑关系映射图如图 14 所示。

```mermaid
erDiagram
    users ||--o{ courses : "1:N 课表归属"
    users ||--o{ ddl_tasks : "1:N 待办归属"
    ddl_tasks ||--o{ study_time_blocks : "1:N 级联时间块"
    users ||--o{ memories : "1:N 个人记忆隔离"
    users ||--o{ kb_documents : "1:N 私有文档隔离"
    users ||--o{ chat_sessions : "1:N 会话归属"
    chat_sessions ||--o{ chat_messages : "1:N 消息归属"

    users {
        int user_id PK
        varchar student_no UK
        varchar username
        varchar password_hash
        varchar college
        varchar major_grade
        boolean is_demo
    }
    courses {
        int course_id PK
        int user_id FK
        varchar course_name
        varchar location
        int day_of_week
        int section_start
        int section_end
        varchar week_type
    }
    ddl_tasks {
        int task_id PK
        int user_id FK
        varchar title
        datetime deadline
        int estimated_minutes
        varchar priority
        varchar status
    }
    study_time_blocks {
        int block_id PK
        int task_id FK
        int user_id FK
        varchar sub_title
        datetime start_time
        datetime end_time
        varchar suggested_location
    }
    memories {
        int memory_id PK
        int user_id FK
        varchar category
        varchar content
        varchar source_type
        varchar vector_id UK
    }
    kb_documents {
        varchar doc_id PK
        int user_id FK
        varchar doc_name
        varchar file_hash
        int chunk_count
        varchar status
    }
    chat_sessions {
        varchar session_id PK
        int user_id FK
        varchar title
    }
    chat_messages {
        int msg_id PK
        varchar session_id FK
        varchar role
        text content
        json citations_json
    }
```

<div align="center"><b>图 14 物理数据库逻辑结构 E-R 映射图</b></div>

---

# 5 需求交叉索引

《软件需求规格说明书》中定义的各项功能需求、非功能需求与本概要设计各层模块、接口及团队负责人的对应关系如表 21 所示。

<div align="center"><b>表 21 《LeoBuddy》需求与模块交叉索引表</b></div>

| 需求编号 | 需求规格描述 | Flutter 跨端视图组件（`leobuddy_app`） | 后端宿主模块与路由（`leobuddy-backend`） | MCP 工具模块与函数（`leobuddy-mcp-server`） | 主责与联调角色 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **F1.1** | 公共校规问答与原文溯源 | `ChatWorkspaceView` + `CitationPopover` | `chatRouter` (`/api/chat/stream`) + `LeoBuddyGraph` | `ragSkillPack.campus_rag_search` | 工具库 + 后端 + 前端 |
| **F1.2** | 个人培养方案上传与私有检索 | `ChatWorkspaceView`（左侧文档区） | `kbRouter` (`/api/kb/upload`) | `ragSkillPack.ingest_personal_document` | 工具库 + 后端 + 前端 |
| **F1.3** | 多模态通知海报/表格截图问答 | `ChatWorkspaceView`（图片上传栏） | `chatRouter` (`/api/chat/upload-image`) + `LeoBuddyGraph` | `ragSkillPack.parse_campus_image` | 工具库 + 后端 + 前端 |
| **F2.1** | 双模华农 1~12 节课表同步与降级 | `ScheduleBoardView`（双模同步弹窗） | `scheduleRouter` (`/api/schedule/sync`) | `scheduleSkillPack.sync_hzau_timetable` (`CampusAdapter`) | 工具库 + 后端 + 前端 |
| **F2.2** | 自然语言/群通知/截图提取 DDL | `ChatWorkspaceView` + `ScheduleBoardView` | `LeoBuddyGraph` + `scheduleRouter` | `scheduleSkillPack.extract_ddl_from_text` | 工具库 + 后端 |
| **F2.3** | 结合课表空档与记忆偏好智能排程 | `PlanPreviewCard` + `ScheduleBoardView` | `LeoBuddyGraph` + `/api/schedule/plan/confirm` | `scheduleSkillPack.plan_study_schedule` (`PreferenceAwarePlanner`) | 工具库 + 后端 + 前端 |
| **F3.1** | 显隐双通道记忆自动沉淀与角标提示 | `ChatWorkspaceView`（`memory_updated` 角标） | `LeoBuddyGraph`（显式）+ `ImplicitMemoryWorker`（隐式） | `memorySkillPack.upsert_user_memory` | 后端 + 工具库 + 前端 |
| **F3.2** | 记忆中心三维分类浏览、搜索与编辑 | `MemoryHubView` | `memoryRouter` (`GET/POST/PUT /api/memories`) | `memorySkillPack.query_user_memories` / `upsert_user_memory` | 前端 + 后端 + 工具库 |
| **F3.3** | 个人记忆物理级一键遗忘与对话前注入 | `MemoryHubView`（二次确认弹窗） | `memoryRouter` (`DELETE`) + `ContextBuilder` | `memorySkillPack.delete_user_memory` | 后端 + 工具库 + 前端 |
| **NF1~4** | 低延迟流式输出、跨端同构与容错降级 | Flutter `ByteStream` 增量渲染 + Web/APK 自适应壳层 | `StreamingResponse` + CORS + 超时重试 | ChromaDB 本地持久化 + `LocalMockSnapshotSource` | 测试与路演组全链路验证 |

---

# 6 测试部分

## 6.1 模块集成测试策略

针对系统采用前后端分离与 MCP 标准工具协议解耦的架构特点，测试与路演组采用**“自底向上 + 契约驱动（Bottom-Up & Contract-Driven）”三阶段模块集成测试策略**，确保在前端或后端尚未全部完工时即可提前发现工具逻辑与边界缺陷。集成测试推进路线如图 15 所示。

```mermaid
flowchart BT
    subgraph Stage1["阶段一：底层基础与 MCP 工具库独立沙盒测试 (第12~24小时)"]
        U_RAG["ragSkillPack 单元测试 - PDF切片/双层隔离/低分截断"]
        U_Sched["scheduleSkillPack 单元测试 - CampusAdapter降级/1-12节换算/冲突检测"]
        U_Mem["memorySkillPack 单元测试 - 0.85阈值去重合并/双写物理删除"]
    end

    subgraph Stage2["阶段二：智能体编排宿主与 REST/SSE 接口集成测试 (第24~48小时)"]
        I_Agent["LeoBuddyGraph + MCPClientBridge 联调 - ReAct多工具串联与超时降级"]
        I_MemPipe["显隐双通道记忆管道联调 - 同步Tool写入与后台异步抽取"]
        I_API["FastAPI 路由与 JWT 数据隔离契约测试"]
    end

    subgraph Stage3["阶段三：三 Tab 前端与全链路端到端验收测试 (第48~72小时)"]
        E2E["全场景黑客松高亮闭环测试 - Demo登录/培养方案问答/群通知排程/记忆遗忘"]
    end

    U_RAG --> I_Agent
    U_Sched --> I_Agent
    U_Mem --> I_Agent
    U_Mem --> I_MemPipe
    I_Agent --> I_API
    I_MemPipe --> I_API
    I_API --> E2E

    classDef s1 fill:#F3E8FF,stroke:#9333EA,stroke-width:1.5px,color:#4C1D95
    classDef s2 fill:#DCFCE7,stroke:#16A34A,stroke-width:1.5px,color:#14532D
    classDef s3 fill:#FEF3C7,stroke:#D97706,stroke-width:2px,color:#78350F
    class U_RAG,U_Sched,U_Mem s1
    class I_Agent,I_MemPipe,I_API s2
    class E2E s3
```

<div align="center"><b>图 15 自底向上三阶段模块集成测试路线图</b></div>

---

## 6.2 一级核心模块集成测试用例

在完成底层函数单元测试的基础上，针对系统的三大一级核心模块（**校园知识库智能问答模块**、**课表与 DDL 智能编排模块**、**个人长期记忆库管理模块**），分别围绕正常业务主流程与异常/错误输入边界设计专项集成测试用例，如表 22 至表 27 所示。

### （1）校园知识库智能问答模块集成测试

<div align="center"><b>表 22 校园知识库智能问答模块集成测试用例 1（正向双层检索与多模态问答）</b></div>

| 项目 | 详细步骤与说明 |
| :--- | :--- |
| **测试编号与目标** | `TC-QA-01`：验证公共校规检索溯源、个人培养方案 PDF 上传隔离检索及通知截图问答完整链路 |
| **输入步骤** | 1. 点击登录页“一键加载：信科院软工24级 Demo 学生”进入 `Tab 1 AI对话助手页`。<br/>2. 点击左侧“上传知识文档”，选择本地《2024级软件工程本科培养方案.pdf》（1.8MB）上传。<br/>3. 在输入框输入：“华农缓考申请有什么规定？另外根据我刚上传的培养方案，毕业最低总学分是多少？”，点击发送。<br/>4. 点击附件栏上传一张《校级创新竞赛答辩安排表.png》截图，输入：“图中软件工程组的答辩教室和截止签到时间是什么？”，点击发送。<br/>5. 切换登录另一个测试账号 `2024317220099`，提问：“刚上传的软工培养方案里毕业最低学分是多少？”。 |
| **预期结果** | 1. 500ms 内完成 Demo 角色登录并跳转至对话工作台。<br/>2. 8 秒内左侧文档区显示《2024级软件工程本科培养方案.pdf》状态为“已就绪”，并提示切片入库成功。<br/>3. 3 秒内开始流式输出回答，顶部显示调用了 `campus_rag_search` 工具；回答准确给出缓考规定及培养方案中的总学分数字，且消息底部生成 2 枚【引用来源胶囊】，点击可分别展开《华中农业大学本科生手册》与《2024级软件工程本科培养方案.pdf》对应页码原文。<br/>4. 系统自动调度 `parse_campus_image` 工具，准确识别并返回截图中软工组的答辩教室与签到时间。<br/>5. 新账号 `2024317220099` 检索时因 `user_id` 隔离无法命中前者的私有 PDF，仅基于公共知识库作答或提示未上传个人培养方案，无跨账号数据泄露。 |

<br/>

<div align="center"><b>表 23 校园知识库智能问答模块集成测试用例 2（非法文件、无关问题防幻觉与超时降级）</b></div>

| 项目 | 详细步骤与说明 |
| :--- | :--- |
| **测试编号与目标** | `TC-QA-02`：验证异常文件拦截、知识库未收录问题防幻觉拒答及大模型网关异常时的原文降级能力 |
| **输入步骤** | 1. 在文档上传处尝试选择一份 `28MB` 的超大 PDF 文件及一份 `.exe` 可执行文件。<br/>2. 上传一份无文字层的纯空白扫描件 `blank_scan.pdf`。<br/>3. 在对话框输入华农完全不存在的虚构政策问题：“请问华农本科生开飞机驾照可以加多少保研综测分？”。<br/>4. 模拟断开外部大模型 Chat 生成端点（保留本地 ChromaDB 正常），提问：“华农本科生休学与复学办理流程是什么？”。 |
| **预期结果** | 1. 前端立即拦截两次非法上传，弹出明确错误提示：“仅支持 20MB 以内的 PDF、MD、TXT 文档”，不向服务端发送无效负载。<br/>2. 后端解析检测到有效字符数过少，标记状态为“解析受限”，友好提示用户上传文字版文档或直接使用图片问答。<br/>3. `campus_rag_search` 检索最高余弦相似度 < `0.65`，返回 `low_confidence: true`；智能体明确回复“当前华农知识库中未检索到与飞机驾照综测加分相关的规定，请以学院最新综测细则为准”，严禁编造加分分值。<br/>4. 后端捕获大模型生成超时重试失败后，触发容错降级逻辑，直接向前端返回本地 ChromaDB 已检索到的《本科生手册·休学与复学》原始条款卡片，界面无白屏崩溃。 |

---

### （2）课表与 DDL 智能编排模块集成测试

<div align="center"><b>表 24 课表与 DDL 智能编排模块集成测试用例 1（双模课表导入与结合记忆偏好的智能排程）</b></div>

| 项目 | 详细步骤与说明 |
| :--- | :--- |
| **测试编号与目标** | `TC-SCHED-01`：验证华农 1~12 节课表快照导入、群通知自动抽取 DDL 及融合个人记忆的无冲突时间块编排 |
| **输入步骤** | 1. 确保当前用户的个人记忆库中存有两条习惯：“不喜欢早八下课后（3-4节）紧接着排自习”、“习惯晚上 19:00 后去第三综合楼自习”。<br/>2. 进入 `Tab 2 课表与日程中心`，点击“双模同步”，选择“一键加载华农标准课表快照”并确认。<br/>3. 回到 `Tab 1 AI对话助手`，直接粘贴群通知文本：“各位同学，操作系统课程设计报告请于本周六晚 22:00 前提交至学习通，预计需要约 4 小时完成，帮我安排一下学习时间”。<br/>4. 查看对话流弹出的【AI 智能排程预览卡片】，点击“一键采纳写入课表”。<br/>5. 切换至 `Tab 2 课表与日程中心` 查看网格课表与右侧 DDL 看板，随后将该任务点击“✓ 标记完成”。 |
| **预期结果** | 1. 记忆中心确认存在上述两条习惯记忆。<br/>2. 500ms 内完成课表加载，7×12 节网格准确渲染出各门课程的名称、教室（如“三综 A305”“逸夫楼 B201”）及对应节次。<br/>3. 智能体依次调用 `extract_ddl_from_text`（准确提取标题“操作系统课程设计报告”、截止时间“周六 22:00”、预估 `240` 分钟）与 `plan_study_schedule`。<br/>4. 预览卡片展示拆解后的 2 个各 2 小时自习时间块：完全避开已有固定课及早八后的 3-4 节时段，优先落在晚间 19:00-21:00 空闲窗，推荐地点显示“📍第三综合楼”，并附带解释说明；点击采纳提示保存成功。<br/>5. 周课表对应网格出现绿色虚线 `[🤖AI排]` 卡片，右侧冲突检测显示“0 冲突”；点击标记完成后状态更新为 `DONE`。 |

<br/>

<div align="center"><b>表 25 课表与 DDL 智能编排模块集成测试用例 2（失效 Cookie 降级、非法时间与满课撞车预警）</b></div>

| 项目 | 详细步骤与说明 |
| :--- | :--- |
| **测试编号与目标** | `TC-SCHED-02`：验证教务 Cookie 失效自动降级、过期截止时间拦截及剩余空闲时长不足时的撞车预警 |
| **输入步骤** | 1. 在 `Tab 2` 打开双模同步弹窗，选择“教务 Cookie 在线同步”，输入一串伪造的过期字符串 `"JSESSIONID=invalid_cookie_123"` 点击同步。<br/>2. 在弹窗弹出的降级提示中点击“切换本地标准快照导入”。<br/>3. 在对话中输入一条截止时间已过期的通知：“帮我安排昨天晚上 8 点截止的毛概小论文”。<br/>4. 在对话中输入一条耗时远超剩余空闲时间的极限任务：“明天中午 12:00 前要完成一份需要 20 小时的深度学习实验，帮我排进课表”。 |
| **预期结果** | 1. `CampusAdapter` 在 5 秒内捕获鉴权失败，不抛出未处理 500 错误，前端清晰提示“教务凭证已失效或连接受限，是否切换本地标准快照导入？”。<br/>2. 点击确认后 1 秒内成功降级导入本地标准课表。<br/>3. 智能体识别到解析出的截止时间早于当前系统时间，拦截排程并主动追问用户确认正确的未来截止日期。<br/>4. `plan_study_schedule` 计算发现明天中午前可用空闲窗口总计仅 4 小时（< 20 小时），返回 `conflict_warning: true`；前端高亮渲染红色【DDL 撞车预警卡片】，列出时间缺口（差 16 小时）并给出优先保障核心时段或调整预期的建议。 |

---

### （3）个人长期记忆库管理模块集成测试

<div align="center"><b>表 26 个人长期记忆库管理模块集成测试用例 1（显隐双通道写入、可视化编辑与物理遗忘）</b></div>

| 项目 | 详细步骤与说明 |
| :--- | :--- |
| **测试编号与目标** | `TC-MEM-01`：验证显式指令同步记住、普通对话异步隐式抽取、记忆中心修改及一键遗忘后的上下文彻底擦除 |
| **输入步骤** | 1. 在 `Tab 1` 发送显式口令：“记住我每周五下午固定要去实验室开组会，不要排其他任务”。<br/>2. 继续发送普通咨询对话：“我是植科院 2025 级农学专业的，请问大二转专业有什么学分绩要求？”。<br/>3. 等待回答流结束 2~3 秒，观察气泡右下角微提示角标，点击角标跳转至 `Tab 3 个人记忆中心`。<br/>4. 在记忆中心找到“每周五下午固定要去实验室开组会”，点击 `[✏️编辑]` 将“周五下午”修改为“周五晚上”并保存。<br/>5. 找到“植科院 2025 级农学专业”卡片，点击 `[🗑️遗忘]`，随后回到 `Tab 1` 新建会话提问：“你还记得我是哪个学院专业的吗？”。 |
| **预期结果** | 1. 智能体当轮同步调用 `upsert_user_memory` 工具，立即回复确认已记住周五下午实验室组会习惯。<br/>2. 智能体先流畅返回华农转专业政策解答（不因提炼记忆增加首字延迟）；回答完成后 3 秒内，气泡旁浮现 `✨ 已更新1条个人记忆` 胶囊。<br/>3. 跳转进入 `Tab 3` 后，“基础画像”分类下准确出现来源为 `[对话隐式提取]` 的“植科院 2025 级农学专业”卡片，“学习习惯”分类下存在来源为 `[对话显式指令]` 的组会卡片。<br/>4. 编辑保存后卡片内容即时更新为“周五晚上”，向量库同步刷新。<br/>5. 点击遗忘后该卡片立即消失；回到新会话提问时，因关系表与 ChromaDB 向量均已物理删除，智能体诚实回答“您目前尚未告诉我您的学院与专业信息”。 |

<br/>

<div align="center"><b>表 27 个人长期记忆库管理模块集成测试用例 2（语义冲突自动覆盖、非法输入校验与清空二次确认）</b></div>

| 项目 | 详细步骤与说明 |
| :--- | :--- |
| **测试编号与目标** | `TC-MEM-02`：验证矛盾偏好更新去重、超长/空白表单拦截及清空全部记忆的防误触保护 |
| **输入步骤** | 1. 用户已有记忆“平时习惯去图书馆二楼自习”；在对话中发送：“记住我现在改去第四综合楼自习了，不去图书馆了”。<br/>2. 进入 `Tab 3 个人记忆中心` 查看自习地点相关记忆条数。<br/>3. 点击 `[+ 手动新增记忆]`，先不填任何内容点击保存；再粘贴一段 350 字的超长文本点击保存。<br/>4. 点击右上角 `[🗑️ 清空全部]` 按钮，在弹出的确认框先点“取消”，再点一次 `[🗑️ 清空全部]` 并点“确认清空”。 |
| **预期结果** | 1. `MemoryDeduplicator` 检测到同一自习地点偏好的语义冲突更新，执行覆盖更新而非新增矛盾条目。<br/>2. 记忆中心仅保留更新后的“现在习惯去第四综合楼自习”1 条记录，不出现“既去图书馆又去不去图书馆”的逻辑冲突。<br/>3. 空白提交与 350 字超长提交均被前端与后端 Pydantic 校验拦截，提示“记忆内容长度需在 1~200 个字符之间”。<br/>4. 首次点“取消”时记忆毫发无损；第二次点“确认清空”后，该用户下属全部记忆卡片与 ChromaDB 向量记录归零，界面展示空状态引导图。 |
