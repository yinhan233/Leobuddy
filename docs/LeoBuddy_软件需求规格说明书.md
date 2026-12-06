<div align="center">

# 华中农业大学
### HUAZHONG AGRICULTURAL UNIVERSITY

<br/>

# 《LeoBuddy（狮搭）》
# 软 件 需 求 规 格 说 明 书

<br/>

**2026-12**

</div>

---

## 版本变更历史

| 版本 | 提交日期 | 主要编制人 | 审核人 | 版本说明 |
| :--- | :--- | :--- | :--- | :--- |
| 1.0 | 2026年12月6日 | 前端组、后端组、MCP工具库组、测试与路演组（yinhan233 等） | 测试与路演组 | 初版基线建立。聚焦华中农业大学个人校园生活智能体（Personal Agent），确立“校园知识库智能问答、课表与 DDL 智能编排、个人长期记忆库管理”三大核心模块，明确基于 MCP 协议与显隐双通道记忆的功能需求、数据字典、性能指标及验收标准。 |
| 1.1 | 2026年12月6日 | 前端组、后端组、MCP工具库组、测试与路演组（yinhan233 等） | 测试与路演组 | 客户端表现层升级为 Flutter 3.x 全平台跨端方案，支持一套 Dart 代码同时构建 Web 网页端及 Android / iOS 原生移动应用，同步更新运行环境与跨端质量属性要求。 |

---

## 目 录

- [1 引言](#1-引言)
  - [1.1 编写目的](#11-编写目的)
  - [1.2 背景](#12-背景)
  - [1.3 术语和缩略词](#13-术语和缩略词)
  - [1.4 参考资料](#14-参考资料)
- [2 任务概述](#2-任务概述)
  - [2.1 项目概述](#21-项目概述)
    - [2.1.1 项目来源及背景](#211-项目来源及背景)
    - [2.1.2 项目目标](#212-项目目标)
    - [2.1.3 系统概述](#213-系统概述)
  - [2.2 用户特点](#22-用户特点)
  - [2.3 假定和约束](#23-假定和约束)
- [3 功能需求](#3-功能需求)
  - [3.1 功能划分](#31-功能划分)
    - [3.1.1 系统功能组成](#311-系统功能组成)
    - [3.1.2 功能编号和优先级](#312-功能编号和优先级)
  - [3.2 功能描述](#32-功能描述)
    - [3.2.1 校园知识库智能问答功能](#321-校园知识库智能问答功能)
    - [3.2.2 课表与 DDL 智能编排功能](#322-课表与-ddl-智能编排功能)
    - [3.2.3 个人长期记忆库管理功能](#323-个人长期记忆库管理功能)
- [4 数据需求](#4-数据需求)
  - [4.1 静态数据](#41-静态数据)
  - [4.2 动态数据](#42-动态数据)
  - [4.3 数据字典](#43-数据字典)
  - [4.4 数据库描述](#44-数据库描述)
- [5 性能需求](#5-性能需求)
  - [5.1 数据精度](#51-数据精度)
  - [5.2 时间特性](#52-时间特性)
  - [5.3 灵活性](#53-灵活性)
- [6 运行需求](#6-运行需求)
  - [6.1 用户界面](#61-用户界面)
  - [6.2 软件接口](#62-软件接口)
  - [6.3 硬件接口](#63-硬件接口)
- [7 其他需求](#7-其他需求)
  - [7.1 验收标准](#71-验收标准)
  - [7.2 质量属性](#72-质量属性)

---

# 1 引言

## 1.1 编写目的

本《软件需求规格说明书》旨在全面、准确地定义华中农业大学个人校园生活智能体系统《LeoBuddy（狮搭）》的功能需求、数据需求、性能指标、运行约束及验收标准，为项目在敏捷冲刺开发（48~72 小时黑客松原型构建及后续工程化迭代）全生命周期提供统一的需求基线。通过明确系统业务边界与交互逻辑，消除需求歧义，降低跨角色协作成本，保障软件最终交付质量。

本说明书的预期读者包括：
1. **赛事评委与课程指导教师**：全面了解《LeoBuddy》的产品定位、核心创新点（双层校园 RAG、偏好感知排程、显隐双通道个人记忆库）、应用场景与工程完备度，评估项目的实用价值与技术深度。
2. **前端/跨端客户端开发工程师**：明确基于 Flutter 构建 Web 与 Android/iOS 自适应多 Tab 导航视图（AI 对话助手、课表与日程中心、个人记忆中心）的交互流程、表单校验规则、流式卡片展示状态及异常反馈要求。
3. **后端与智能体编排工程师**：明确用户认证、会话流式通信、LangGraph 状态机流转、显隐双通道记忆触发时机以及数据持久化规范。
4. **MCP 工具库开发工程师**：明确校园知识检索、个人文档向量化、双模课表适配器（`CampusAdapter`）、多源 DDL 提取与智能排程算法的输入输出边界及降级容错规则。
5. **测试与路演演示人员**：依据本文档的功能用例扩展分支、时间特性指标与第 7 章验收标准设计集成测试用例、准备预置演示数据及黑客松路演脚本。

## 1.2 背景

待开发的软件系统名称为《LeoBuddy》（中文名“狮搭”，寓意华中农业大学狮山学子的专属智能学习生活搭子），本项目由华中农业大学学生四人敏捷研发团队自主提出并共同负责设计与开发，系统的最终用户为华中农业大学全体在校本科生与研究生，实施与应用环境立足于华中农业大学校园学习生活场景。在外部系统关系上，本系统作为独立运行的轻量化个人智能体（Personal Agent）平台，一方面通过工具层封装的双模校园数据适配器（`CampusAdapter`）与华中农业大学教务系统课表结构建立标准化兼容映射（支持教务授权同步与离线标准快照导入），另一方面通过 OpenAI 兼容通用接口协议对接云端大语言/多模态视觉模型或本地 Ollama 推理服务，并在内部通过模型上下文协议（MCP）实现核心智能体宿主服务与外部技能工具库的松耦合通信。本系统的开发目的在于解决当前高校学子在日常学习生活中面临的三大突出痛点：其一，校规制度、选课保研政策、缓考与办事流程分散在学校官网、学院通知与学生手册中，传统关键词搜索效率低下，而通用大模型缺乏华农校本语料易产生“幻觉”；其二，课程表与散落在各课程群长文本、海报截图中的作业截止日期（DDL）彼此割裂，学生难以结合自身空闲课时科学拆解和规划任务；其三，现有校园问答工具多为无状态的“一次性对话机器”，无法记住学生的学院专业、作息习惯与常去自习地点（如第三综合楼、图书馆），缺乏个性化陪伴与主动规划能力。针对上述问题，本项目通过深度融合校本私有双层知识库、多源 DDL 智能编排引擎与透明可控的个人长期记忆库，打造真正“懂狮山规则、懂个人习惯、能主动排程”的个人校园智能体。

## 1.3 术语和缩略词

1. **Personal Agent（个人智能体）**：围绕个体用户构建、具备自主环境感知、长期个性化记忆、工具调用（Tool Use）与任务规划执行能力的专属人工智能助手。
2. **MCP（Model Context Protocol，模型上下文协议）**：一种开放标准协议，用于规范大语言模型宿主应用（MCP Client/Host）与外部数据源、工具服务（MCP Server）之间的工具发现、参数校验与上下文传输。
3. **RAG（Retrieval-Augmented Generation，检索增强生成）**：在调用大模型生成回答前，先从向量知识库中检索与用户问题高度相关的校本规章或个人文档片段作为上下文注入，从而抑制大模型幻觉并提供原文溯源的技术架构。
4. **LangGraph**：基于有向状态图（StateGraph）的智能体工作流编排框架，支持循环推理（ReAct）、条件分支路由、状态持久化与流式事件输出。
5. **DDL（Deadline，截止日期）**：高校学习场景中课程作业、实验报告、项目答辩、竞赛报名或行政审批的最后提交期限。
6. **CampusAdapter（双模校园数据适配器）**：本系统工具库中设计的统一教务数据接入层，支持“在线教务 Cookie 解析模式”与“本地华农标准 Mock 快照模式”无缝切换，保障离线演示与断网环境下的高可用性。
7. **显隐双通道记忆（Explicit & Implicit Dual-Channel Memory）**：结合“显式指令同步写入”（用户主动要求“记住某偏好”时立即调用工具落库）与“隐式对话异步抽取”（对话轮次结束后由后台轻量任务自动提炼用户画像事实）的混合长期记忆机制。
8. **SSE（Server-Sent Events，服务端推送事件）**：基于 HTTP 的单向流式通信协议，用于后端向前端实时推送大模型逐字生成内容、MCP 工具调用状态及记忆更新通知。

## 1.4 参考资料

[1] 窦万峰. 软件工程方法与实践(第三版)[M]. 北京: 机械工业出版社, 2016.
[2] 全国信息技术标准化技术委员会. 计算机软件需求规格说明规范: GB/T 9385-2008[S]. 北京: 中国标准出版社, 2008.
[3] 华中农业大学教务处. 华中农业大学本科生手册(2025年版)[Z]. 武汉: 华中农业大学, 2025.
[4] Yao S, Zhao J, Yu D, et al. ReAct: Synergizing Reasoning and Acting in Language Models[C]//International Conference on Learning Representations (ICLR). 2023: 1-18.
[5] Lewis P, Perez E, Piktus A, et al. Retrieval-Augmented Generation for Knowledge-Intensive NLP Tasks[J]. Advances in Neural Information Processing Systems, 2020, 33: 9459-9474.
[6] Anthropic. Model Context Protocol (MCP) Specification (2025 Revision)[EB/OL]. https://modelcontextprotocol.io/specification, 2025-11-20.
[7] LangChain Inc. LangGraph Documentation[EB/OL]. https://langchain-ai.github.io/langgraph/, 2026-03-15.
[8] Google Flutter Team. Flutter Multi-Platform Documentation[EB/OL]. https://docs.flutter.dev/, 2026-02-01.

---

# 2 任务概述

## 2.1 项目概述

### 2.1.1 项目来源及背景

本项目为面向校园真实痛点的黑客松创新实战自选项目。华中农业大学校园占地约 4.95 平方公里（约 7425 亩），教学楼（第一至第四综合楼、逸夫楼等）与学生公寓区（荟园、博园、桃园、橘园、竹苑）跨度较大，学生日常学习节奏紧凑、跨楼栋通勤频繁。通过校内调研发现，学生在日常学业管理中普遍存在以下高频困扰：
1. **校情政策检索难**：面对选课退补选规则、学分绩（GPA）折算、推免细则、体测免测申请、本专业培养方案学分核对等问题，信息分散在多份 PDF 附件与网页通知中，人工翻阅耗时且易看漏版本；
2. **多源 DDL 整理与排程繁琐**：课程作业通知往往以微信/QQ 群长段文字、课程海报或表格截图形式下发，学生需手动抄录进日历，且缺乏能结合华农 1~12 节作息课表空档自动拆解学习计划的智能工具；
3. **通用 AI 缺乏个人上下文记忆**：每次向通用聊天机器人求助排课或复习计划时，都必须重复交代“我是信科院大三学生”“我周三下午满课”“我不喜欢早八下课后接着自习”等个人背景。

针对上述问题，本项目拟研究并实现《LeoBuddy（狮搭）》个人校园智能体，将“校本/个人双层 RAG 问答”“双模课表与多源 DDL 智能排程”以及“可视化个人长期记忆库”融为一体，达成“提问即有据可查、发通知即自动入历排程、越对话越懂用户习惯”的智能化校园增效效果。

### 2.1.2 项目目标

1. **应用与体验目标**：打造一款轻量化、可本地一键部署、面向华农学子的专属效率型 Personal Agent。用户可在 3 秒内通过预设 Demo 账号或学号登录体验，实现校园政策问答准确率高且带原文溯源、群通知文本/截图一键转化为无冲突日程规划、个人记忆透明可查可控。
2. **技术与工程目标**：采用前后端分离与 MCP 工具协议解耦架构。客户端前端基于 Flutter 3.x（Dart 3 + Material 3 + Riverpod）构建跨平台多 Tab 自适应界面，实现一套代码同时编译运行 Web 网页端及 Android / iOS 原生移动应用；后端基于 Python FastAPI + LangGraph 实现 ReAct 智能体循环与 SSE 流式推送；工具层基于 FastMCP 封装独立可测的校园知识检索、课表同步与智能排程技能包；存储层采用 SQLAlchemy ORM（无缝兼容本地 SQLite 与生产 MySQL 8.0）配合嵌入式 ChromaDB 向量库与内存/Redis 双模缓存，在 48~72 小时敏捷周期内高质量完成端到端工程闭环。

### 2.1.3 系统概述

系统的总体工作流程围绕用户与智能体的多模态交互、MCP 工具协同及长期记忆闭环展开，系统总体工作流程如图 1 所示。

```mermaid
flowchart TD
    Start(["🚀 用户进入 LeoBuddy"]) --> Auth{"已登录或选择 Demo 体验账号?"}
    Auth -->|"否"| Login["🔐 学号登录 / 一键加载华农Demo角色"]
    Login --> InitWorkspace["🏠 进入主界面 (多Tab导航)"]
    Auth -->|"是"| InitWorkspace

    InitWorkspace --> TabRoute{"选择核心功能交互路径"}

    %% 路径1：校园知识库智能问答
    TabRoute -->|"Tab1 提问校规/培养方案/发图"| LoadMem1["🧠 检索并注入用户长期记忆上下文"]
    LoadMem1 --> QAType{"是否包含图片附件?"}
    QAType -->|"是"| VLMParse["🖼️ 调用多模态视觉模型解析海报/表格内容"]
    QAType -->|"否"| RAGCall["📚 MCP调用双层知识库检索 (公共校规 + 私有文档)"]
    VLMParse --> RAGCall
    RAGCall --> CiteGen["✍️ 大模型结合检索片段生成带引用溯源回答"]
    CiteGen --> AsyncMem["✨ 后台异步抽取对话隐式记忆并推送更新角标"]

    %% 路径2：课表与DDL智能编排
    TabRoute -->|"Tab1/Tab2 课表同步与DDL排程"| SyncCheck{"已导入华农课表?"}
    SyncCheck -->|"否"| AdapterSync["📅 CampusAdapter双模同步 (教务Cookie / 本地Mock快照)"]
    AdapterSync --> DDLInput["📥 输入自然语言 / 粘贴群通知 / 上传通知截图"]
    SyncCheck -->|"是"| DDLInput
    DDLInput --> ParseDDL["⚙️ MCP调用DDL解析器提取截止时间/课程/优先级"]
    ParseDDL --> SmartPlan["🧩 结合周课表空闲节次 + 个人作息记忆自动排程与冲突预警"]
    SmartPlan --> ConfirmPlan["✅ 用户预览时间块并确认写入日程看板"]
    ConfirmPlan --> AsyncMem

    %% 路径3：个人长期记忆库管理
    TabRoute -->|"Tab3 个人记忆中心 / 显式指令"| MemAction{"记忆操作类型"}
    MemAction -->|"对话显式指令: 记住..."| SyncUpsert["💾 MCP同步调用记忆写入工具并即时反馈"]
    MemAction -->|"记忆中心可视化管理"| VisualCRUD["🗂️ 按画像/习惯/目标分类查看、新增、编辑或一键遗忘"]
    SyncUpsert --> EndNode(["🏁 完成交互并持久化状态"])
    VisualCRUD --> EndNode
    AsyncMem --> EndNode

    classDef startEnd fill:#90EE90,stroke:#2E8B57,stroke-width:2px,color:#003300
    classDef process fill:#E0F2FE,stroke:#0284C7,stroke-width:2px,color:#0C4A6E
    classDef decision fill:#FEF08A,stroke:#CA8A04,stroke-width:2px,color:#713F12
    classDef mcp fill:#F3E8FF,stroke:#9333EA,stroke-width:2px,color:#4C1D95

    class Start,EndNode startEnd
    class Login,InitWorkspace,LoadMem1,VLMParse,CiteGen,ConfirmPlan,VisualCRUD,AsyncMem process
    class Auth,TabRoute,QAType,SyncCheck,MemAction decision
    class RAGCall,AdapterSync,ParseDDL,SmartPlan,SyncUpsert mcp
```

<div align="center"><b>图 1 LeoBuddy 系统总体工作流程图</b></div>

<br/>

如图 1 所示，系统将完成以下三大核心功能（与 3.1 部分功能划分严格一致）：
1. **校园知识库智能问答功能**
   - 华农公共知识库检索问答（覆盖本科生手册、选课/保研/体测规定、校园办事流程）并输出原文引用溯源标签；
   - 个人专属文档上传与私有知识库构建（支持上传本专业培养方案 PDF/Markdown、课程大纲并进行向量切片入库）；
   - 多模态图文问答（支持上传校园通知海报、选课表格截图，提取图文信息并结合知识库作答）。
2. **课表与 DDL 智能编排功能**
   - 双模华农课表同步（通过 `CampusAdapter` 支持教务系统 Cookie 在线同步或本地华农标准 1~12 节课表 Mock 快照一键导入）；
   - 多源 DDL 智能提取（支持自然语言对话、粘贴课程群通知长文本、上传通知/课表截图自动识别任务名称、截止时间、关联课程与紧急度）；
   - 个性化智能排程与冲突预警（综合课表空闲节次与【个人长期记忆库】中的作息/自习地点偏好拆解子任务排入日历，对时间重叠或临期任务触发高亮预警）。
3. **个人长期记忆库管理功能**
   - 显隐双通道记忆自动沉淀（支持对话中“记住……”显式指令同步写入，以及日常对话结束后后台异步提炼学院专业、学习习惯、近期目标并推送“已更新记忆”提示）；
   - 记忆中心可视化分类管理（在独立 Tab 按“基础画像、学习习惯、近期目标”分类展示记忆卡片，支持手动新增、编辑修正及一键删除遗忘，确保上下文注入透明可控）。

## 2.2 用户特点

1. **最终用户（华中农业大学本科生、研究生）**
   - **教育水平与技术能力**：具备高等教育背景，熟练使用智能手机与 Web 浏览器，熟悉与 AI 聊天助手的自然语言交互方式，无需专门培训即可上手。
   - **核心诉求与行为特征**：学业任务密集，高频使用课程群与教务课表；对回答准确性（尤其学分、保研、缓考规定）要求高，反感大模型编造政策；期望最少的手工表单录入（倾向直接粘贴群通知或发截图自动建待办）。
   - **预期使用频度**：学期内日均打开 2~5 次；选课周、期中/期末考试周及大作业集中提交期日均交互可达 10 次以上。
2. **系统维护与知识库运营人员（项目开发团队 / 学生技术社团维护者）**
   - **教育水平与技术能力**：计算机、软件工程或相关专业本科及以上水平，熟悉 Python、FastAPI、Markdown 文档整理及基本的向量数据库索引更新脚本操作。
   - **维护频度**：每学期初例行更新一次华农校历、作息时间配置与新版学生手册语料（低频维护）。

## 2.3 假定和约束

1. **开发期限与团队协作约束**
   - 核心可演示 MVP 需在 **48~72 小时黑客松冲刺周期**内完成端到端开发、联调与集成测试；
   - 团队固定为 4 人分工（前端 1 人、后端与编排 1 人、MCP 工具库 1 人、测试与路演 PPT 1 人），系统架构必须支持前后端接口 Mock 与 MCP 工具独立沙盒测试，避免串行阻塞。
2. **经济可行性**
   - **部署成本**：优先支持个人笔记本或单台轻量云服务器本地化一键启动（SQLite + 嵌入式 ChromaDB + 本地进程通信），服务器硬性支出为 **0 元**（若部署轻量云主机约 30~60 元/月）；
   - **模型调用成本**：采用 OpenAI 兼容网关接入高性价比国产 API（如 DeepSeek / Qwen 系列）或本地免费开源模型（Ollama 运行 Qwen2.5/Qwen2.5-VL），黑客松开发与千次测试对话总 API 成本低于 **20 元**，经济可行性极高。
3. **技术与运行环境可行性**
   - **校园网络与教务环境约束**：考虑到华农教务系统存在内网限制、验证码或维护窗口，系统通过 `CampusAdapter` 强制内置完整的华农标准课表本地 Mock 快照数据，假定外网或教务不可达时系统仍能 100% 演示核心排程闭环；
   - **模型接口协议约束**：所有文本生成、视觉理解与向量化调用统一遵循 OpenAI SDK 兼容标准，通过 `.env` 环境变量热切换模型端点。
4. **法律与隐私安全可行性**
   - 严格遵循《中华人民共和国个人信息保护法》，用户导入的个人课表、私有文档及个人记忆库均按 `user_id` 严格逻辑隔离；
   - 用户教务同步所需的临时凭证仅用于单次拉取解析，不在日志中明文落盘；记忆中心提供完整的“查看、修改与彻底遗忘（物理删除）”权利。

---

# 3 功能需求

## 3.1 功能划分

### 3.1.1 系统功能组成

采用面向对象分析方法对系统进行功能建模。LeoBuddy 系统由**校园知识库智能问答功能**、**课表与 DDL 智能编排功能**和**个人长期记忆库管理功能**三大核心功能模块组成，同时包含支撑个人数据隔离的轻量级身份认证与 Demo 角色切换基础能力。系统总体用例图如图 2 所示。

```mermaid
flowchart LR
    Student(["👤 华农学生用户"])
    LLM(["🤖 OpenAI兼容大模型/多模态网关"])
    JW(["🏫 华农教务系统 / 本地Mock源"])

    subgraph System["LeoBuddy 个人校园智能体系统"]
        direction TB
        UC1(["1. 校园知识库智能问答功能"])
        UC1_1(["检索公共校规问答与引用溯源"])
        UC1_2(["上传个人专属文档入库"])
        UC1_3(["多模态通知/表格图片问答"])

        UC2(["2. 课表与 DDL 智能编排功能"])
        UC2_1(["双模同步华农周课表"])
        UC2_2(["多源自动提取 DDL 待办"])
        UC2_3(["结合记忆偏好的智能排程与冲突预警"])

        UC3(["3. 个人长期记忆库管理功能"])
        UC3_1(["对话显隐双通道自动沉淀记忆"])
        UC3_2(["记忆中心分类查看与编辑"])
        UC3_3(["一键遗忘删除与上下文注入检索"])
    end

    Student --> UC1
    Student --> UC2
    Student --> UC3

    UC1 -.->|"<<include>>"| UC1_1
    UC1 -.->|"<<extend>>"| UC1_2
    UC1 -.->|"<<extend>>"| UC1_3

    UC2 -.->|"<<include>>"| UC2_1
    UC2 -.->|"<<include>>"| UC2_2
    UC2 -.->|"<<include>>"| UC2_3

    UC3 -.->|"<<include>>"| UC3_1
    UC3 -.->|"<<include>>"| UC3_2
    UC3 -.->|"<<include>>"| UC3_3

    UC1_1 --> LLM
    UC1_3 --> LLM
    UC2_1 --> JW
    UC2_2 --> LLM
    UC2_3 --> LLM
    UC3_1 --> LLM

    classDef actor fill:#FEF3C7,stroke:#D97706,stroke-width:2px,color:#78350F
    classDef mainUC fill:#DCFCE7,stroke:#16A34A,stroke-width:2px,color:#14532D
    classDef subUC fill:#E0F2FE,stroke:#0284C7,stroke-width:1.5px,color:#0C4A6E

    class Student,LLM,JW actor
    class UC1,UC2,UC3 mainUC
    class UC1_1,UC1_2,UC1_3,UC2_1,UC2_2,UC2_3,UC3_1,UC3_2,UC3_3 subUC
```

<div align="center"><b>图 2 LeoBuddy 系统总体用例图</b></div>

<br/>

如图 2 所示：
- **校园知识库智能问答功能**：支持学生针对华农校本政策发起自然语言提问，系统联合公共知识库与用户上传的私有培养方案文档执行混合向量检索，并支持附带海报/表格图片进行多模态解析问答，所有政策类回答均附带来源出处标签。
- **课表与 DDL 智能编排功能**：支持通过双模适配器导入华农 1~12 节标准课表，从日常对话、粘贴的群通知文本或截图中自动结构化抽取 DDL 任务，并结合课表空闲时间块与用户的个人作息偏好记忆生成无冲突的子任务排程方案。
- **个人长期记忆库管理功能**：在每次对话中检索用户画像注入上下文，同时支持用户通过显式口令同步记录偏好或在对话后异步提炼新记忆，并在“记忆中心”提供可视化的分类增删改查与一键遗忘能力。

### 3.1.2 功能编号和优先级

系统各一级功能与子功能的编号及开发优先级如表 1 所示（功能名称与 2.1.3 及图 2 保持严格一致）。

<div align="center"><b>表 1 LeoBuddy 系统功能优先级表</b></div>

| 功能编号 | 一级功能名称 | 子功能编号 | 子功能描述 | 优先级 |
| :--- | :--- | :--- | :--- | :--- |
| F1 | 校园知识库智能问答功能 | F1.1 | 华农公共知识库检索问答与原文引用溯源 | 高 |
| F1 | 校园知识库智能问答功能 | F1.2 | 个人专属文档（PDF/MD）上传解析与私有知识库检索 | 高 |
| F1 | 校园知识库智能问答功能 | F1.3 | 多模态校园通知海报/表格截图问答 | 中 |
| F2 | 课表与 DDL 智能编排功能 | F2.1 | 双模华农课表同步（教务 Cookie 同步 / 本地 Mock 快照导入） | 高 |
| F2 | 课表与 DDL 智能编排功能 | F2.2 | 多源 DDL 待办自动提取（自然语言 / 群通知长文本 / 截图） | 高 |
| F2 | 课表与 DDL 智能编排功能 | F2.3 | 结合课表空档与个人记忆偏好的 AI 智能排程及冲突预警 | 高 |
| F3 | 个人长期记忆库管理功能 | F3.1 | 显隐双通道个人记忆自动抽取与更新角标提示 | 高 |
| F3 | 个人长期记忆库管理功能 | F3.2 | 记忆中心三维分类（基础画像/学习习惯/近期目标）查询与编辑 | 高 |
| F3 | 个人长期记忆库管理功能 | F3.3 | 个人记忆一键遗忘删除与对话前语义上下文注入 | 高 |

---

## 3.2 功能描述

### 3.2.1 校园知识库智能问答功能

#### （1）功能定义与文字叙述

校园知识库智能问答功能旨在为华农学子提供零幻觉、有据可依的校情与学业解答服务。系统底层维护“公共校园知识库（`public_campus_kb`）”与“用户私有知识库（`user_private_kb`）”双层向量索引：公共库预置《华中农业大学本科生手册》、选课退补选办法、推免保研细则、体测规定及常用办事指南；私有库允许学生上传本专业培养方案（PDF/Markdown/TXT）或课程大纲，系统自动执行文本提取、语义分块与 Embedding 入库。提问时，学生可直接输入文字或附带通知截图，智能体通过 MCP 协议调用知识检索工具与多模态解析工具，在流式输出回答的同时，于气泡底部展示检索命中的文档标题、章节及原文摘要片段。校园知识库智能问答功能用例图如图 3 所示。

```mermaid
flowchart LR
    User(["👤 华农学生用户"])
    Model(["🤖 大语言/多模态视觉网关"])

    subgraph QA_Boundary["校园知识库智能问答子系统"]
        U_Main(["发起校园与学业智能问答"])
        U_Pub(["检索华农公共政策库"])
        U_Pri(["检索个人私有文档库"])
        U_Cite(["生成带引用溯源的流式回答"])
        U_Upload(["上传个人培养方案/大纲文档"])
        U_Img(["上传通知海报/表格截图解析"])
    end

    User --> U_Main
    User --> U_Upload
    U_Main -.->|"<<include>>"| U_Pub
    U_Main -.->|"<<include>>"| U_Pri
    U_Main -.->|"<<include>>"| U_Cite
    U_Main -.->|"<<extend>>"| U_Img

    U_Pub --> Model
    U_Pri --> Model
    U_Cite --> Model
    U_Upload --> Model
    U_Img --> Model

    classDef actor fill:#FEF3C7,stroke:#D97706,stroke-width:2px,color:#78350F
    classDef uc fill:#E0F2FE,stroke:#0284C7,stroke-width:1.5px,color:#0C4A6E
    class User,Model actor
    class U_Main,U_Pub,U_Pri,U_Cite,U_Upload,U_Img uc
```

<div align="center"><b>图 3 校园知识库智能问答功能用例图</b></div>

#### （2）主要用例场景描述

本模块的核心用例包括“检索校园政策与个人知识库问答”（表 2）及“上传个人专属文档构建私有知识库”（表 3）。

<div align="center"><b>表 2 检索校园政策与个人知识库问答用例场景描述</b></div>

| 用例要素 | 详细说明 |
| :--- | :--- |
| **用例名称** | 检索校园政策与个人知识库问答 |
| **范围** | LeoBuddy AI 对话助手与 MCP 知识检索子系统 |
| **级别** | 用户目标 |
| **主要参与者** | 华农学生用户、MCP 知识检索服务、OpenAI 兼容大模型网关 |
| **涉众及其关注点** | **学生用户**：希望快速获得针对自身学院年级的准确政策解答，并能看到原文出处以核实真伪；若附带通知图片希望能直接读懂图内表格与要求。<br/>**智能体后端**：希望低延迟获取高相关度知识切片与个人记忆画像，流式稳定返回前端。<br/>**MCP 工具服务**：希望准确执行混合向量检索并过滤低相似度噪声切片。 |
| **前置条件** | 用户已通过学号登录或处于 Demo 角色体验态；公共校园知识库已完成初始化加载。 |
| **主成功场景** | 1. 用户在“AI 对话助手”Tab 输入问题（如“华农缓考怎么申请？另外按我的培养方案毕业还差多少专业选修学分？”），可选附带一张通知图片，点击发送。<br/>2. 系统读取当前用户的长期记忆画像（如“信息学院软件工程 2024 级”）注入会话上下文。<br/>3. 若消息含图片附件，系统调用多模态视觉接口提取图片中的文字与表格结构化信息。<br/>4. LangGraph 智能体判定需查阅知识库，通过 MCP 协议调用 `campus_rag_search` 工具，同时检索公共知识库与该用户的私有文档向量集合。<br/>5. MCP 工具返回 Top-K（默认 K=4，余弦相似度 ≥ 0.65）文本切片及来源元数据（文档名、章节号、页码）。<br/>6. 大模型结合个人画像与知识切片流式生成回答，前端实时渲染回答正文与“正在查阅《本科生手册》…”工具状态卡片。<br/>7. 回答生成完毕，系统在消息底部附上可展开的【参考来源胶囊】（含文档标题与原文摘录），并持久化本次会话记录。 |
| **扩展（异常与替代分支）** | **0-1 用户请求过程中网络连接中断**：<br/>0-1-1 前端捕获 SSE 流异常中断，保留已渲染的部分文本与用户输入框原草稿；<br/>0-1-2 界面提示“网络连接中断，点击重试继续提问”。<br/>**3-1 上传图片格式不支持或分辨率过低无法识别**：<br/>3-1-1 系统校验仅允许 PNG/JPG/WEBP 且单张 ≤ 10MB，不符则前端即时拦截并提示原因；<br/>3-1-2 若视觉模型返回图片模糊无法辨认，智能体礼貌提示用户重新上传清晰截图或直接粘贴文字。<br/>**5-1 向量检索最高相似度低于阈值（< 0.65，知识库未收录该问题）**：<br/>5-1-1 MCP 工具返回空切片集与 `low_confidence: true` 标记；<br/>5-1-2 智能体明确告知用户“当前华农知识库及您的个人文档中暂未收录该具体规定，建议核实教务处最新通知”，严禁编造虚假校规条款。<br/>**6-1 大模型 API 响应超时（> 20s）或限流报错**：<br/>6-1-1 后端自动执行最多 1 次指数退避重试；<br/>6-1-2 若仍失败，降级返回已检索到的原始政策文档摘录卡片供用户直接阅读，并提示“AI 总结服务繁忙，已为您直接展示相关原文片段”。 |
| **成功保证** | 用户获得贴合个人专业背景的准确解答及可溯源的原文引用卡片；对话历史正确写入数据库。 |

<br/>

<div align="center"><b>表 3 上传个人专属文档构建私有知识库用例场景描述</b></div>

| 用例要素 | 详细说明 |
| :--- | :--- |
| **用例名称** | 上传个人专属文档构建私有知识库 |
| **范围** | 个人知识库管理与文档向量化管道 |
| **级别** | 用户目标 |
| **主要参与者** | 华农学生用户、MCP 文档解析与向量化工具 |
| **涉众及其关注点** | **学生用户**：希望一键上传培养方案 PDF 或课程大纲 Markdown 后即可立刻针对文档内容提问，且文档仅自己可见。<br/>**MCP 工具服务**：希望解析文本无乱码、分块保留标题层级语义，并绑定 `user_id` 元数据隔离存储。 |
| **前置条件** | 用户已登录系统，本地持有待上传的 PDF / Markdown / TXT 格式文档。 |
| **主成功场景** | 1. 用户在对话助手附件栏点击“上传知识文档”，选择本地文件（如《2024级软件工程本科培养方案.pdf》）。<br/>2. 前端校验文件格式（`.pdf` / `.md` / `.txt`）与体积（≤ 20MB），上传至后端文件接收接口。<br/>3. 后端保存原始文件并通过 MCP 调用 `ingest_personal_document` 工具。<br/>4. 工具解析提取正文文本，按语义段落与滑动窗口（chunk_size=500，overlap=80）切分文本块。<br/>5. 工具调用 Embedding 接口生成向量，连同 `{user_id, doc_id, doc_name, page_no}` 元数据写入 ChromaDB 私有集合，并在关系库更新文档状态为“已就绪”。<br/>6. 前端显示“文档解析入库完成（共生成 N 个知识片段），现在可以向我提问啦！”。 |
| **扩展（异常与替代分支）** | **2-1 文件超出 20MB 或格式非法（如 `.exe` / `.zip`）**：<br/>2-1-1 前端立即阻止上传并弹出提示“仅支持 20MB 以内的 PDF、MD、TXT 文档”。<br/>**4-1 上传的 PDF 为纯扫描图片件且无文本层**：<br/>4-1-1 解析器检测到提取有效字符数 < 20，自动触发提示“检测到扫描版 PDF，建议使用截图问答或上传文字版文档”，将文档状态标记为“解析受限”。<br/>**5-1 同一用户重复上传同名同哈希文档**：<br/>5-1-1 系统通过 SHA-256 校验识别重复文件，提示“该文档已在您的私有知识库中，是否覆盖更新？”，避免向量库产生冗余切片。 |
| **成功保证** | 个人文档切片准确写入 ChromaDB 并与 `user_id` 强绑定，后续问答可即时检索命中该文档内容。 |

#### （3）领域业务建模（CRC 卡片与业务类图）

通过名词抽取法与职责驱动分析，构建校园知识库智能问答模块的 CRC（类-职责-协作）分析表（表 4）与业务类图（图 4）。

<div align="center"><b>表 4 校园知识库智能问答模块核心类 CRC 分析表</b></div>

| 类名（类型） | 核心职责（Responsibilities） | 协作类（Collaborators） |
| :--- | :--- | :--- |
| `ChatWorkspaceView`（边界类） | 接收用户文本/图片/文档输入；流式渲染 Markdown 回答、MCP 工具调用进度卡片与原文引用溯源胶囊。 | `QAController` |
| `QAController`（控制类） | 协调用户会话上下文、加载用户记忆画像、路由调用 LangGraph 问答工作流并推送 SSE 事件流。 | `RAGRetrieverTool`, `VisionParserTool`, `QASession` |
| `RAGRetrieverTool`（控制类/MCP工具） | 封装文档分块入库逻辑；对 `public_campus_kb` 与当前用户的 `user_private_kb` 执行混合检索与相似度阈值过滤。 | `KnowledgeDocument`, `DocumentChunk`, `CitationItem` |
| `VisionParserTool`（控制类/MCP工具） | 调用 OpenAI 兼容多模态模型提取校园通知海报、表格截图中的关键文本信息。 | `QAController` |
| `KnowledgeDocument`（实体类） | 记录公共及个人知识文档的元数据（文档ID、归属用户、文件名、哈希值、切片数量、状态）。 | `DocumentChunk` |
| `CitationItem`（实体类） | 封装单条回答引用的溯源信息（来源文档名称、页码/章节、匹配度得分、原文摘要）。 | `QASession` |

```mermaid
classDiagram
    class ChatWorkspaceView {
        <<boundary>>
        +String inputPrompt
        +File attachedFile
        +sendQuestion() void
        +uploadPersonalDoc() void
        +renderStreamChunk(chunk) void
        +renderCitations(citations) void
    }

    class QAController {
        <<control>>
        +handleChatStream(userId, sessionId, prompt, imageUrl) SSEStream
        +handleDocUpload(userId, file) DocUploadResult
    }

    class RAGRetrieverTool {
        <<control>>
        +Float similarityThreshold
        +Int topK
        +campusRagSearch(userId, query, scope) List~CitationItem~
        +ingestPersonalDocument(userId, filePath) Int
    }

    class VisionParserTool {
        <<control>>
        +parseCampusImage(imageUrl, userHint) String
    }

    class KnowledgeDocument {
        <<entity>>
        +String docId
        +Int ownerUserId
        +String title
        +String scopeType
        +String fileHash
        +Int chunkCount
        +String parseStatus
    }

    class DocumentChunk {
        <<entity>>
        +String chunkId
        +String docId
        +String content
        +Int pageNo
        +List~Float~ embedding
    }

    class CitationItem {
        <<entity>>
        +String docTitle
        +String sectionOrPage
        +Float score
        +String snippet
    }

    ChatWorkspaceView --> QAController : 提交提问与文档
    QAController --> RAGRetrieverTool : MCP协议调用检索/入库
    QAController --> VisionParserTool : MCP协议解析截图
    RAGRetrieverTool --> KnowledgeDocument : 管理文档元数据
    KnowledgeDocument "1" *-- "many" DocumentChunk : 切片包含
    RAGRetrieverTool ..> CitationItem : 组装溯源结果
```

<div align="center"><b>图 4 校园知识库智能问答功能业务类图</b></div>

#### （4）系统动态行为建模（顺序图与活动图）

校园知识库智能问答功能的对象交互顺序图如图 5 所示，跨角色垂直泳道活动图如图 6 所示。

```mermaid
sequenceDiagram
    actor User as 👤 华农学生用户
    participant UI as 🖥️ ChatWorkspaceView
    participant Agent as 🧠 QAController (LangGraph)
    participant MCP as 🛠️ MCP RAG/Vision Server
    participant VDB as 🗄️ ChromaDB 向量库
    participant LLM as 🤖 OpenAI兼容模型网关

    User->>UI: 输入政策/培养方案问题 (可选附图)
    UI->>Agent: POST /api/chat/stream (prompt, image_url)
    Agent->>Agent: 加载用户长期记忆画像 (学院/年级/偏好)

    opt 附带校园通知/表格截图
        Agent->>MCP: call_tool("parse_campus_image", image_url)
        MCP->>LLM: Vision 多模态图文提取请求
        LLM-->>MCP: 返回结构化图片文本摘要
        MCP-->>Agent: 返回图片解析结果
    end

    Agent->>LLM: ReAct 推理判定需调用知识库检索
    LLM-->>Agent: 返回 tool_call: campus_rag_search(query)
    Agent-->>UI: SSE 推送状态事件 (正在检索华农知识库...)
    Agent->>MCP: call_tool("campus_rag_search", {user_id, query})
    MCP->>LLM: 请求 Query Embedding 向量化
    LLM-->>MCP: 返回查询向量
    MCP->>VDB: 混合检索 public_campus_kb + user_private_kb
    VDB-->>MCP: 返回 Top-K 切片及来源元数据
    MCP-->>Agent: 返回过滤后的切片列表与 CitationItem[]

    Agent->>LLM: 注入画像 + 知识切片请求流式生成回答
    loop Token 流式输出
        LLM-->>Agent: 返回增量文本 Token
        Agent-->>UI: SSE 推送 token 事件
        UI-->>User: 实时打字机渲染回答正文
    end
    Agent-->>UI: SSE 推送 citations 事件 (原文出处胶囊)
    UI-->>User: 展示可点击展开的政策原文引用卡片
```

<div align="center"><b>图 5 校园知识库智能问答功能顺序图</b></div>

```mermaid
flowchart TD
    subgraph UserLane["👤 用户泳道"]
        U1(["发起提问或上传培养方案/通知图"]) --> U2["查看流式回答与查阅进度"]
        U2 --> U3(["展开核对底部政策原文引用胶囊"])
    end

    subgraph AgentLane["🧠 智能体编排后端泳道"]
        A1["接收请求并注入个人记忆画像"] --> A2{"是否含图片?"}
        A2 -->|"是"| A3["调度视觉解析工具"]
        A2 -->|"否"| A4["ReAct决策调度RAG工具"]
        A3 --> A4
        A4 --> A5{"命中有效知识切片? (score >= 0.65)"}
        A5 -->|"是"| A6["组装防幻觉Prompt流式生成并附带Citation"]
        A5 -->|"否"| A7["诚实告知未收录该规定并给出核实建议"]
    end

    subgraph MCPLane["🛠️ MCP工具库与向量库泳道"]
        M1["提取图片表格/海报文字"]
        M2["执行公共库+个人私有库双层向量检索"]
        M3["阈值过滤与封装来源页码摘要"]
    end

    U1 --> A1
    A3 --> M1 --> A4
    A4 --> M2 --> M3 --> A5
    A6 --> U2
    A7 --> U2

    classDef uNode fill:#DCFCE7,stroke:#16A34A,stroke-width:1.5px,color:#14532D
    classDef aNode fill:#E0F2FE,stroke:#0284C7,stroke-width:1.5px,color:#0C4A6E
    classDef mNode fill:#F3E8FF,stroke:#9333EA,stroke-width:1.5px,color:#4C1D95
    class U1,U2,U3 uNode
    class A1,A2,A3,A4,A5,A6,A7 aNode
    class M1,M2,M3 mNode
```

<div align="center"><b>图 6 校园知识库智能问答功能活动图</b></div>

---

### 3.2.2 课表与 DDL 智能编排功能

#### （1）功能定义与文字叙述

课表与 DDL 智能编排功能致力于解决大学生“课表死板、通知散乱、任务扎堆”的时间管理难题。系统内置贴合华中农业大学标准作息（上午 1~4 节、下午 5~8 节、晚上 9~12 节，支持 1~20 教学周及单双周解析）的周课表引擎：
1. **双模课表同步**：通过 `CampusAdapter` 提供两种接入模式——既支持填入华农教务系统有效会话 Cookie 在线拉取本学期课表，也提供一键加载预置“华农标准模拟课表快照（Mock）”及 ICS/JSON 导入功能，确保黑客松演示与离线使用零阻碍；
2. **多源 DDL 自动提取**：用户无需手动逐项填表，只需在对话框说一句“下周三晚 10 点前交软件工程概要设计”、直接粘贴一段百字课程群通知文本、或上传一张写有截止日期的作业通知截图，系统即可自动解析出任务标题、所属课程、精确截止时间戳、预估耗时与优先级；
3. **偏好感知的 AI 智能排程与冲突预警**：系统读取用户本周课表的所有空闲时间窗，并主动结合【个人长期记忆库】中的个性化习惯（例如“不喜欢早八课后紧接着自习”“偏好晚上在第三综合楼自习”“单次专注时长 90 分钟”），将复杂 DDL 自动拆解为可执行的学习时间块（`StudyTimeBlock`），同时自动检测多个 DDL 撞车或时间块与已有课程冲突的情况，给出高亮预警与备选调整方案。课表与 DDL 智能编排功能用例图如图 7 所示。

```mermaid
flowchart LR
    User(["👤 华农学生用户"])
    JW(["🏫 华农教务 / 本地Mock快照"])
    Model(["🤖 大语言/多模态模型网关"])

    subgraph Sched_Boundary["课表与 DDL 智能编排子系统"]
        S_Sync(["双模同步华农周课表"])
        S_Online(["教务Cookie在线抓取解析"])
        S_Mock(["一键导入本地标准Mock课表"])
        S_DDL(["多源提取创建 DDL 待办"])
        S_ImgDDL(["从群通知长文本/截图抽取DDL"])
        S_Plan(["AI结合课表空档与记忆偏好智能排程"])
        S_Conflict(["检测日程冲突与临期高亮预警"])
    end

    User --> S_Sync
    User --> S_DDL
    User --> S_Plan

    S_Sync -.->|"<<extend>>"| S_Online
    S_Sync -.->|"<<include>>"| S_Mock
    S_DDL -.->|"<<include>>"| S_ImgDDL
    S_Plan -.->|"<<include>>"| S_Conflict

    S_Online --> JW
    S_Mock --> JW
    S_ImgDDL --> Model
    S_Plan --> Model

    classDef actor fill:#FEF3C7,stroke:#D97706,stroke-width:2px,color:#78350F
    classDef uc fill:#DCFCE7,stroke:#16A34A,stroke-width:1.5px,color:#14532D
    class User,JW,Model actor
    class S_Sync,S_Online,S_Mock,S_DDL,S_ImgDDL,S_Plan,S_Conflict uc
```

<div align="center"><b>图 7 课表与 DDL 智能编排功能用例图</b></div>

#### （2）主要用例场景描述

本模块的核心用例包括“双模同步华农周课表”（表 5）及“多源提取 DDL 并执行个性化智能排程”（表 6）。

<div align="center"><b>表 5 双模同步华农周课表用例场景描述</b></div>

| 用例要素 | 详细说明 |
| :--- | :--- |
| **用例名称** | 双模同步华农周课表 |
| **范围** | 课表与日程中心及 MCP `CampusAdapter` 工具模块 |
| **级别** | 用户目标 |
| **主要参与者** | 华农学生用户、`CampusAdapter` 课表适配器、教务系统/本地 Mock 数据源 |
| **涉众及其关注点** | **学生用户**：希望快速把本学期课程表（含课程名、任课教师、周次、星期、节次 1~12 节、上课地点如“三综 A302”）导入系统并在网格日历直观查看。<br/>**测试与演示人员**：希望在无校园内网或无真实教务账号时，一键加载真实的华农特色课表完成流畅演示。 |
| **前置条件** | 用户已登录系统并进入“课表与日程中心”Tab 或在对话中发起“同步课表”指令。 |
| **主成功场景** | 1. 用户点击“同步/导入课表”按钮，选择同步模式（“教务 Cookie 在线同步”或“一键加载华农标准课表快照”）。<br/>2. 系统后端通过 MCP 调用 `sync_hzau_timetable` 工具，传入 `mode` 及可选凭证。<br/>3. `CampusAdapter` 根据模式获取原始课表数据，将其标准化解析为统一课程结构（课程名称、教室地点、起始周-结束周、单双周标志、星期 1~7、起始节次-结束节次，并自动映射华农作息具体起止钟点）。<br/>4. 系统清理当前学期旧同步记录或按课程代码去重合并，批量写入 `courses` 数据表。<br/>5. 前端实时刷新 7×12 节网格周课表视图，展示当前教学周课程卡片。 |
| **扩展（异常与替代分支）** | **2-1 在线模式下教务 Cookie 过期、验证码拦截或校园内网不可达**：<br/>2-1-1 `CampusAdapter` 在 5 秒超时阈值内捕获鉴权失败或连接超时异常；<br/>2-1-2 系统向用户弹出清晰提示：“教务系统连接受限或凭证已过期，是否立即切换为【本地标准快照导入】或手动调整？”，用户确认后 1 秒内无缝降级完成 Mock 课表加载。<br/>**3-1 存在同一时间段双周/单周交替课程或重修叠课**：<br/>3-1-1 解析器保留全部课程记录，根据当前所选教学周动态过滤单双周显示；若同周同节次真冲突，课表网格以双色角标并列展示并标注“叠课提醒”。 |
| **成功保证** | 用户本学期全部课程准确落库并在周课表网格按华农 1~12 节作息正确渲染，为后续空闲时间块计算提供精准输入。 |

<br/>

<div align="center"><b>表 6 多源提取 DDL 并执行个性化智能排程用例场景描述</b></div>

| 用例要素 | 详细说明 |
| :--- | :--- |
| **用例名称** | 多源提取 DDL 并执行个性化智能排程 |
| **范围** | AI 对话助手、课表与日程中心及 MCP 排程引擎 |
| **级别** | 用户目标 |
| **主要参与者** | 华农学生用户、LangGraph 编排器、MCP 排程服务、OpenAI 兼容模型网关 |
| **涉众及其关注点** | **学生用户**：希望直接把课程群通知丢给 Agent 就能自动建好 DDL，并且排出的复习/写作业时段避开自己的满课日与反感时段。<br/>**MCP 排程工具**：确保推荐的时间块绝不与已有固定课程及已锁定的时间块发生时间重叠。 |
| **前置条件** | 用户已登录；系统内已有用户课表数据（若为空则全周工作时段视为空闲）及基础个人记忆。 |
| **主成功场景** | 1. 用户在对话框粘贴一段课程群通知（或上传作业通知截图）并发送，例如：“【软件工程】请各组于周日 22:00 前提交需求规格与概要设计两份文档，预计耗时约 6 小时，帮我安排进这周课表”。<br/>2. 系统若检测到截图则先执行多模态识别，随后通过 MCP 调用 `extract_ddl_items` 工具抽取结构化字段：`{title, course_name, deadline, estimated_minutes: 360, priority: "HIGH"}`。<br/>3. 智能体读取用户的【个人长期记忆】（如“不喜欢早八课后立刻自习”“习惯晚上 19:00-21:30 在三综自习”）。<br/>4. 智能体通过 MCP 调用 `plan_study_schedule` 工具，传入待排 DDL、本周固定课程列表、已有日程块及用户记忆偏好约束。<br/>5. 排程算法计算截止时间前的所有可用空闲窗口，剔除偏好规避时段，将 6 小时任务拆分为 3 个各 2 小时的子任务时间块（如周四晚 19:00-21:00、周五下午 15:00-17:00、周六晚 19:00-21:00），并执行冲突校验。<br/>6. 前端在对话流与“课表日程”Tab 展示【AI 智能排程预览卡片】（标明推荐理由：“已避开您周三满课及早八后时段，优先安排在晚间三综自习时段”）。<br/>7. 用户点击“一键采纳排程”（或微调某个时间块），系统将 DDL 任务与生成的 `StudyTimeBlock` 正式写入数据库并在周课表中以虚线/高亮色块展示。 |
| **扩展（异常与替代分支）** | **2-1 通知文本未包含明确截止日期或解析出的时间早于当前系统时间**：<br/>2-1-1 系统识别时间缺失或已过期，主动追问用户：“检测到该任务截止时间不明确/已过期，请确认具体的截止日期和时间”。<br/>**5-1 截止日期前剩余空闲总时长不足以容纳预估耗时（严重撞车冲突）**：<br/>5-1-1 `plan_study_schedule` 返回 `conflict_warning: true` 及可用最大时长缺口说明；<br/>5-1-2 系统高亮弹出【DDL 撞车预警卡片】，优先填满高优空闲块，并建议用户压缩低优先级待办或启用周末弹性时段。<br/>**7-1 用户对推荐的某个时间块不满意**：<br/>7-1-1 用户直接回复“把周五下午那块改到周六上午”或在日历看板中手动编辑/删除该时间块，系统重新执行冲突校验后更新落库。 |
| **成功保证** | 多源通知准确转化为结构化 DDL 记录，生成的学习时间块与固定课表零冲突且符合用户个人记忆偏好。 |

#### （3）领域业务建模（CRC 卡片与业务类图）

课表与 DDL 智能编排模块的 CRC 分析表如表 7 所示，业务类图如图 8 所示。

<div align="center"><b>表 7 课表与 DDL 智能编排模块核心类 CRC 分析表</b></div>

| 类名（类型） | 核心职责（Responsibilities） | 协作类（Collaborators） |
| :--- | :--- | :--- |
| `ScheduleBoardView`（边界类） | 展示华农 7×12 节周课表网格、DDL 倒计时列表、冲突预警横幅及智能排程采纳预览卡片。 | `ScheduleController` |
| `ScheduleController`（控制类） | 处理前端课表查询、手动待办增删改、排程方案确认及与智能体对话编排的联动。 | `CampusAdapterTool`, `DDLPlannerTool`, `CourseItem`, `DDLTask` |
| `CampusAdapterTool`（控制类/MCP工具） | 封装在线教务 Cookie 抓取解析与本地华农标准课表 Mock 快照读取的双模适配与自动降级。 | `CourseItem` |
| `DDLPlannerTool`（控制类/MCP工具） | 从自然语言/群通知提取结构化 DDL；结合空闲时间窗与记忆偏好生成子任务时间块并做冲突检测。 | `CourseItem`, `DDLTask`, `StudyTimeBlock`, `ConflictAlert` |
| `CourseItem`（实体类） | 存储单门课程的名称、教师、教学楼教室、起止周、单双周及星期节次信息。 | `ScheduleController` |
| `DDLTask`（实体类） | 存储待办任务标题、关联课程、截止时间、预估分钟数、优先级与完成状态。 | `StudyTimeBlock` |
| `StudyTimeBlock`（实体类） | 存储智能排程拆解出的具体执行时间块（日期、起止时间、推荐地点、排程状态）。 | `DDLTask` |

```mermaid
classDiagram
    class ScheduleBoardView {
        <<boundary>>
        +Int currentWeek
        +triggerTimetableSync(mode, cookie) void
        +submitDDLText(rawText) void
        +confirmSchedulePlan(planId) void
        +toggleTaskDone(taskId) void
    }

    class ScheduleController {
        <<control>>
        +getWeeklyView(userId, weekNo) WeeklyScheduleDTO
        +syncCourses(userId, mode, cookie) SyncResultDTO
        +applyGeneratedPlan(userId, blocks) Boolean
    }

    class CampusAdapterTool {
        <<control>>
        +syncHzauTimetable(mode, cookieStr) List~CourseItem~
        +loadMockSnapshot(majorProfile) List~CourseItem~
    }

    class DDLPlannerTool {
        <<control>>
        +extractDDLFromContent(text, currentTime) List~DDLTask~
        +planStudySchedule(tasks, courses, memories) SchedulePlanResult
        +detectTimeConflicts(courses, blocks) List~ConflictAlert~
    }

    class CourseItem {
        <<entity>>
        +Int courseId
        +Int userId
        +String courseName
        +String location
        +Int dayOfWeek
        +Int startSection
        +Int endSection
        +String weekRange
        +String weekType
    }

    class DDLTask {
        <<entity>>
        +Int taskId
        +Int userId
        +String title
        +String courseName
        +DateTime deadline
        +Int estimatedMinutes
        +String priority
        +String status
    }

    class StudyTimeBlock {
        <<entity>>
        +Int blockId
        +Int taskId
        +DateTime startTime
        +DateTime endTime
        +String suggestedPlace
        +String reasonNote
        +Boolean isConfirmed
    }

    ScheduleBoardView --> ScheduleController : 交互请求
    ScheduleController --> CampusAdapterTool : MCP调用同步课表
    ScheduleController --> DDLPlannerTool : MCP调用解析与排程
    CampusAdapterTool ..> CourseItem : 生成标准课程实例
    DDLPlannerTool ..> DDLTask : 解析生成待办
    DDLTask "1" *-- "many" StudyTimeBlock : 拆解排程块
```

<div align="center"><b>图 8 课表与 DDL 智能编排功能业务类图</b></div>

#### （4）系统动态行为建模（顺序图与活动图）

课表同步、DDL 提取与偏好感知排程的顺序图如图 9 所示，垂直泳道活动图如图 10 所示。

```mermaid
sequenceDiagram
    actor User as 👤 华农学生用户
    participant UI as 🖥️ 对话/课表前端视图
    participant Backend as 🧠 Schedule/Agent 后端
    participant MCP as 🛠️ MCP Schedule Server
    participant DB as 💾 SQLite/MySQL 数据库
    participant LLM as 🤖 OpenAI兼容模型网关

    Note over User,DB: 阶段一：双模同步华农课表
    User->>UI: 点击“导入华农课表”(选择在线Cookie或Mock快照)
    UI->>Backend: POST /api/schedule/sync (mode, cookie)
    Backend->>MCP: call_tool("sync_hzau_timetable", {mode, cookie})
    alt 在线教务抓取成功
        MCP-->>Backend: 返回解析后的华农1-12节课程列表
    else Cookie失效或内网不通
        MCP->>MCP: 自动捕获异常并读取本地标准Mock课表快照
        MCP-->>Backend: 返回Mock课程列表 + fallback提示标记
    end
    Backend->>DB: 批量写入/更新 courses 表
    Backend-->>UI: 返回周课表数据并渲染7x12网格

    Note over User,LLM: 阶段二：多源提取DDL与结合记忆偏好智能排程
    User->>UI: 粘贴群作业通知文本并请求“帮我排进本周空闲时间”
    UI->>Backend: POST /api/chat/stream (notification_text)
    Backend->>DB: 查询用户固定课表 courses + 个人作息记忆 memories
    DB-->>Backend: 返回本周课程节次与偏好(如"晚间三综自习/避开早八后")
    Backend->>MCP: call_tool("extract_ddl_from_text", {text})
    MCP->>LLM: 结构化抽取标题/截止时间/预计耗时/优先级
    LLM-->>MCP: 返回 DDLTask JSON
    MCP-->>Backend: 返回待排 DDLTask

    Backend->>MCP: call_tool("plan_study_schedule", {task, courses, memories})
    MCP->>MCP: 计算空闲时间窗 -> 过滤规避时段 -> 拆分子任务块 -> 冲突校验
    MCP-->>Backend: 返回推荐时间块 StudyTimeBlock[] 及推荐理由
    Backend-->>UI: SSE 推送排程预览卡片与冲突检测结果
    User->>UI: 点击“一键采纳排程”
    UI->>Backend: POST /api/schedule/plan/confirm (task, blocks)
    Backend->>DB: 事务写入 ddl_tasks 与 study_time_blocks 表
    Backend-->>UI: 刷新周课表视图与DDL倒计时看板
```

<div align="center"><b>图 9 课表与 DDL 智能编排功能顺序图</b></div>

```mermaid
flowchart TD
    subgraph UserSwim["👤 用户泳道"]
        SU1(["粘贴课程群通知 / 上传作业截图"]) --> SU2["预览AI拆解的时间块与排程理由"]
        SU2 --> SU3{"是否满意推荐时段?"}
        SU3 -->|"是"| SU4(["点击一键采纳写入课表日历"])
        SU3 -->|"否"| SU5["对话提出调整或手动微调时段"]
        SU5 --> SU4
    end

    subgraph AgentSwim["🧠 智能体后端泳道"]
        SA1["接收多源输入并读取用户固定课表"] --> SA2["从记忆库加载用户作息与自习地点偏好"]
        SA2 --> SA3["调度MCP工具执行DDL解析与排程计算"]
        SA3 --> SA4["向前端返回排程预览卡片或冲突预警"]
        SA4 --> SA5["持久化确认后的DDL及时间块数据"]
    end

    subgraph MCPSwim["🛠️ MCP排程工具泳道"]
        SM1["抽取任务名称/截止时间/预估耗时"] --> SM2["扫描截止前1-12节课表空闲窗口"]
        SM2 --> SM3["按记忆偏好权重打分排序空闲时段"]
        SM3 --> SM4{"空闲总时长 >= 预估耗时?"}
        SM4 -->|"是"| SM5["拆分为无冲突的专注学习时间块"]
        SM4 -->|"否"| SM6["生成最大可用排程并附加撞车预警信息"]
    end

    SU1 --> SA1
    SA3 --> SM1
    SM5 --> SA4
    SM6 --> SA4
    SA4 --> SU2
    SU4 --> SA5

    classDef uFill fill:#DCFCE7,stroke:#16A34A,stroke-width:1.5px,color:#14532D
    classDef aFill fill:#E0F2FE,stroke:#0284C7,stroke-width:1.5px,color:#0C4A6E
    classDef mFill fill:#F3E8FF,stroke:#9333EA,stroke-width:1.5px,color:#4C1D95
    class SU1,SU2,SU3,SU4,SU5 uFill
    class SA1,SA2,SA3,SA4,SA5 aFill
    class SM1,SM2,SM3,SM4,SM5,SM6 mFill
```

<div align="center"><b>图 10 课表与 DDL 智能编排功能活动图</b></div>

---

### 3.2.3 个人长期记忆库管理功能

#### （1）功能定义与文字叙述

个人长期记忆库管理功能是《LeoBuddy》区别于普通单轮问答工具的核心差异化模块，赋予智能体持续演进的“长期个性化认知”。系统将个人记忆划分为三大标准维度：**基础画像（`profile`，如学院专业、年级、培养层次）**、**学习与生活习惯（`habit`，如常去自习楼栋、专注时长偏好、早晚作息禁忌）**、**近期目标与状态（`goal`，如正在备考六级、冲刺黑客松、准备保研夏令营）**。

在记忆写入侧，系统采用**显隐结合双通道机制**：
1. **显式同步通道**：当用户在对话中明确发出记忆指令（如“记住我是信息学院 24 级软工专业的，平时喜欢去第三综合楼自习”），ReAct 智能体在当轮同步调用 MCP `upsert_user_memory` 工具立即落库并口头确认；
2. **隐式异步通道**：在普通问答或排程对话结束后，后台轻量级 `ImplicitMemoryWorker` 异步分析本轮对话中透露的新增个人事实，经语义去重与冲突合并后自动写入记忆库，并通过 SSE 推送一枚轻量的“✨ 已更新个人记忆”微提示角标，不阻塞主对话响应速度。

在记忆管控侧，系统提供独立的**“个人记忆中心（Tab 3）”**可视化界面，用户可随时按分类浏览智能体对自己的全部认知卡片（含记忆来源：对话提取 / 手动添加、更新时间），支持手动新增记忆、行内编辑修正理解偏差的记忆，以及一键彻底遗忘（同时从关系数据库与 ChromaDB 向量索引中物理清除），充分保障个人智能体的透明性与可控性。个人长期记忆库管理功能用例图如图 11 所示。

```mermaid
flowchart LR
    User(["👤 华农学生用户"])
    Model(["🤖 大语言模型网关"])

    subgraph Mem_Boundary["个人长期记忆库管理子系统"]
        M_Explicit(["显式口令同步写入记忆"])
        M_Implicit(["对话后异步隐式抽取记忆"])
        M_Dedupe(["记忆语义去重与冲突覆盖合并"])
        M_Manage(["记忆中心分类浏览与搜索"])
        M_Edit(["手动新增与编辑修正记忆"])
        M_Forget(["一键遗忘物理删除记忆"])
        M_Inject(["对话前检索相关记忆注入上下文"])
    end

    User --> M_Explicit
    User --> M_Manage
    M_Manage -.->|"<<extend>>"| M_Edit
    M_Manage -.->|"<<extend>>"| M_Forget
    M_Explicit -.->|"<<include>>"| M_Dedupe
    M_Implicit -.->|"<<include>>"| M_Dedupe

    M_Explicit --> Model
    M_Implicit --> Model
    M_Inject --> Model

    classDef actor fill:#FEF3C7,stroke:#D97706,stroke-width:2px,color:#78350F
    classDef uc fill:#FCE7F3,stroke:#DB2777,stroke-width:1.5px,color:#831843
    class User,Model actor
    class M_Explicit,M_Implicit,M_Dedupe,M_Manage,M_Edit,M_Forget,M_Inject uc
```

<div align="center"><b>图 11 个人长期记忆库管理功能用例图</b></div>

#### （2）主要用例场景描述

本模块的核心用例包括“对话中显隐双通道自动沉淀个人记忆”（表 8）及“在记忆中心可视化管理与遗忘个人记忆”（表 9）。

<div align="center"><b>表 8 对话中显隐双通道自动沉淀个人记忆用例场景描述</b></div>

| 用例要素 | 详细说明 |
| :--- | :--- |
| **用例名称** | 对话中显隐双通道自动沉淀个人记忆 |
| **范围** | AI 对话编排引擎、后台异步记忆提取器及 MCP 记忆服务 |
| **级别** | 用户目标、系统目标 |
| **主要参与者** | 华农学生用户、LangGraph 编排器、`ImplicitMemoryWorker`、MCP 记忆服务 |
| **涉众及其关注点** | **学生用户**：希望不用填繁琐的个人资料问卷，在日常聊天中自然提到的专业、习惯就能被记住，并在下次排程或问答中自动生效，同时不会拖慢聊天速度。<br/>**系统后端**：避免重复写入高度雷同的冗余记忆，当用户新习惯与旧记忆矛盾时能够自动更新覆盖。 |
| **前置条件** | 用户已登录并进行对话交互。 |
| **主成功场景** | 1. **通道 A（显式指令）**：用户在对话中输入“记住我周三晚上固定有社团例会，别排自习”。<br/>2. 智能体识别到显式记忆意图，同步调用 MCP `upsert_user_memory` 工具（类别 `habit`）。<br/>3. MCP 工具在记忆向量集合中检索该用户已有相似记忆（相似度 ≥ 0.85 则执行更新覆盖，否则插入新记录），同步更新 SQLite/MySQL `memories` 表与 ChromaDB 向量索引，智能体当轮回复“好的，已为您记住：周三晚固定有社团例会，后续排程将自动避开”。<br/>4. **通道 B（隐式抽取）**：用户在普通问答中顺带提到“我是动科动医学院大二的，最近在准备大学生英语六级”。<br/>5. 智能体先正常快速流式回答用户的英语六级报名政策问题。<br/>6. 回答流结束后，后端触发异步任务 `ImplicitMemoryWorker`，调用轻量提示词从该轮问答中提炼出两条候选事实：`[profile] 动科动医学院大二学生`、`[goal] 正在备考大学英语六级`。<br/>7. 异步任务调用 MCP `upsert_user_memory` 完成语义去重入库，并通过事件通道向前端推送 `memory_updated` 通知，聊天气泡旁浮现“✨ 已更新 2 条个人记忆（点击查看）”微胶囊。 |
| **扩展（异常与替代分支）** | **3-1 新记忆与旧记忆发生语义冲突（如之前记录“常去图书馆自习”，现说“最近改去四综自习了”）**：<br/>3-1-1 记忆工具检索到同一主题旧记忆，判定为状态变更，将旧记录更新为最新表述并刷新 `updated_at` 时间戳，避免上下文同时注入矛盾偏好。<br/>**6-1 普通寒暄或纯客观政策提问（如“校医院几点下班”）不含任何个人属性信息**：<br/>6-1-1 `ImplicitMemoryWorker` 抽取结果为空数组 `[]`，直接静默结束，不写入垃圾数据，也不推送角标打扰用户。<br/>**7-1 异步抽取时大模型接口偶发超时**：<br/>7-1-1 后台任务捕获异常并记录警告日志，不影响前端已经成功展示的主回答内容。 |
| **成功保证** | 用户的有效个人事实无重复、无矛盾地存入关系库与向量库，下一轮对话与智能排程可即时检索生效。 |

<br/>

<div align="center"><b>表 9 在记忆中心可视化管理与遗忘个人记忆用例场景描述</b></div>

| 用例要素 | 详细说明 |
| :--- | :--- |
| **用例名称** | 在记忆中心可视化管理与遗忘个人记忆 |
| **范围** | 个人记忆中心（Tab 3）前后端模块 |
| **级别** | 用户目标 |
| **主要参与者** | 华农学生用户、记忆管理服务 |
| **涉众及其关注点** | **学生用户**：清楚知道 AI 记住了自己的哪些信息，能够随时纠错或彻底删除不希望保留的隐私信息。 |
| **前置条件** | 用户已登录并切换至底部/顶部导航栏的“个人记忆中心”Tab。 |
| **主成功场景** | 1. 系统按“全部 / 基础画像 / 学习习惯 / 近期目标”展示当前用户的记忆卡片列表，每张卡片显示记忆内容、分类标签、来源（对话自动提取 / 手动添加）及最后更新时间，顶部支持关键词搜索。<br/>2. **手动新增**：用户点击“+ 新增记忆”，选择分类（如“学习习惯”），输入内容（≤ 200 字，如“单次专注学习不超过 90 分钟”），点击保存，系统同步写入数据库与向量库。<br/>3. **编辑修正**：用户点击某张记忆卡片的“编辑”图标，修改文本或切换分类后保存，系统同步更新关系表记录与对应向量切片。<br/>4. **一键遗忘**：用户点击某张卡片的“遗忘（删除）”按钮（或点击“清空全部记忆”并二次确认），系统立即从关系数据库及 ChromaDB 向量集合中物理移除对应记录，界面即时刷新并提示“已彻底遗忘该条记忆”。 |
| **扩展（异常与替代分支）** | **2-1 用户提交空白记忆内容或字符长度超过 200 字**：<br/>2-1-1 前端表单校验拦截，输入框高亮提示“记忆内容需在 1~200 个字符之间”。<br/>**4-1 用户点击“清空全部个人记忆”危险操作**：<br/>4-1-1 系统强制弹出二次确认对话框：“清空后 LeoBuddy 将遗忘您的所有专业画像与排程偏好，且不可恢复，确认继续吗？”，仅在用户确认后执行级联清理。 |
| **成功保证** | 关系数据库 `memories` 表与 ChromaDB 记忆向量索引保持强一致，删除后的记忆绝不再出现在后续对话 Prompt 中。 |

#### （3）领域业务建模（CRC 卡片与业务类图）

个人长期记忆库管理模块的 CRC 分析表如表 10 所示，业务类图如图 12 所示。

<div align="center"><b>表 10 个人长期记忆库管理模块核心类 CRC 分析表</b></div>

| 类名（类型） | 核心职责（Responsibilities） | 协作类（Collaborators） |
| :--- | :--- | :--- |
| `MemoryHubView`（边界类） | 按三维分类渲染个人记忆卡片墙；提供关键词搜索、新增弹窗、行内编辑、一键遗忘二次确认及对话页更新角标跳转。 | `MemoryController` |
| `MemoryController`（控制类） | 处理前端对个人记忆的 CRUD 请求，确保数据库与向量库双写一致性。 | `MemoryMCPTool`, `MemoryItem` |
| `ImplicitMemoryWorker`（控制类） | 在每轮对话结束后异步分析对话文本，识别新增个人画像、习惯或目标并调用记忆工具落库。 | `MemoryMCPTool` |
| `MemoryMCPTool`（控制类/MCP工具） | 提供标准化的记忆语义检索、冲突消解合并写入（Upsert）与物理删除接口。 | `MemoryItem` |
| `MemoryItem`（实体类） | 封装单条个人记忆的主键、所属用户、三维分类、文本内容、来源类型、向量ID及时间戳。 | `MemoryController` |

```mermaid
classDiagram
    class MemoryHubView {
        <<boundary>>
        +String selectedCategory
        +String searchKeyword
        +loadMemories(category, keyword) void
        +createMemory(category, content) void
        +updateMemory(memId, content, category) void
        +forgetMemory(memId) void
    }

    class MemoryController {
        <<control>>
        +listUserMemories(userId, category, keyword) List~MemoryItem~
        +manualAddMemory(userId, dto) MemoryItem
        +editMemory(userId, memId, dto) MemoryItem
        +deleteMemory(userId, memId) Boolean
    }

    class ImplicitMemoryWorker {
        <<control>>
        +extractAndSaveAsync(userId, userMsg, assistantMsg) Int
    }

    class MemoryMCPTool {
        <<control>>
        +Float dedupeThreshold
        +upsertUserMemory(userId, category, content, source) MemoryItem
        +queryRelevantMemories(userId, query, topK) List~MemoryItem~
        +removeMemoryVector(vectorId) Boolean
    }

    class MemoryItem {
        <<entity>>
        +Int memoryId
        +Int userId
        +String category
        +String content
        +String sourceType
        +String vectorId
        +Boolean isActive
        +DateTime updatedAt
    }

    MemoryHubView --> MemoryController : REST接口调用
    MemoryController --> MemoryMCPTool : 同步双写关系库与向量库
    ImplicitMemoryWorker --> MemoryMCPTool : 后台异步提炼写入
    MemoryMCPTool --> MemoryItem : 持久化与语义去重
```

<div align="center"><b>图 12 个人长期记忆库管理功能业务类图</b></div>

#### （4）系统动态行为建模（顺序图与活动图）

个人长期记忆库管理功能的显隐双通道写入与可视化遗忘顺序图如图 13 所示，活动图如图 14 所示。

```mermaid
sequenceDiagram
    actor User as 👤 华农学生用户
    participant UI as 🖥️ 对话页 / 记忆中心页
    participant Backend as 🧠 Agent / Memory 后端
    participant Worker as ⚡ ImplicitMemoryWorker
    participant MCP as 🛠️ MCP Memory Server
    participant Store as 💾 DB + ChromaDB

    Note over User,Store: 场景A：对话结束后隐式异步沉淀记忆
    User->>UI: 发送对话："我是信科院大三的，不喜欢早八课后自习"
    UI->>Backend: POST /api/chat/stream
    Backend-->>UI: 正常流式返回回答正文
    Backend->>Worker: 异步派发对话文本 extractAndSaveAsync()
    Worker->>MCP: call_tool("upsert_user_memory", {category, content, source:"implicit"})
    MCP->>Store: 检索相似记忆 (阈值>=0.85则合并更新，否则新增)
    Store-->>MCP: 返回写入成功的 MemoryItem
    MCP-->>Worker: 返回新增/更新条数 (count=2)
    Worker-->>UI: 推送 memory_updated 事件 ("✨ 已更新2条个人记忆")

    Note over User,Store: 场景B：用户在记忆中心手动修正或一键遗忘
    User->>UI: 切换到“个人记忆中心”Tab，点击某条记忆“遗忘”
    UI->>Backend: DELETE /api/memories/{memory_id}
    Backend->>MCP: call_tool("delete_user_memory", {user_id, memory_id})
    MCP->>Store: 事务删除 SQLite/MySQL 记录 + 移除 ChromaDB 对应向量
    Store-->>MCP: 确认物理清除完成
    MCP-->>Backend: 返回 success=true
    Backend-->>UI: 返回删除成功响应
    UI-->>User: 列表移除该记忆卡片并提示“已彻底遗忘”
```

<div align="center"><b>图 13 个人长期记忆库管理功能顺序图</b></div>

```mermaid
flowchart TD
    Start(["🧠 触发个人记忆变更事件"]) --> Channel{"触发通道类型?"}

    Channel -->|"对话显式口令 (记住...)"| ExpCall["ReAct同步调用 upsert_user_memory"]
    Channel -->|"对话结束隐式分析"| ImpCheck{"是否包含新个人事实?"}
    Channel -->|"记忆中心手动操作"| ManualOp{"用户操作类型"}

    ImpCheck -->|"否 (纯客观问答)"| Ignore(["静默结束，不写冗余数据"])
    ImpCheck -->|"是"| ExpCall

    ExpCall --> SimSearch["在用户记忆向量集中检索最相似条目"]
    SimSearch --> Conflict{"相似度 >= 0.85 或同属性更新?"}
    Conflict -->|"是"| MergeUpdate["覆盖更新已有记忆文本与向量"]
    Conflict -->|"否"| InsertNew["插入新记忆记录与向量索引"]
    MergeUpdate --> Notify(["返回确认 / 推送 ✨已更新记忆角标"])
    InsertNew --> Notify

    ManualOp -->|"新增 / 编辑"| SimSearch
    ManualOp -->|"一键遗忘删除"| ConfirmDel["二次确认后同步删除关系表记录与向量切片"]
    ConfirmDel --> CleanDone(["刷新记忆卡片墙，后续上下文不再注入"])

    classDef trigger fill:#FEF08A,stroke:#CA8A04,stroke-width:1.5px,color:#713F12
    classDef act fill:#FCE7F3,stroke:#DB2777,stroke-width:1.5px,color:#831843
    classDef done fill:#DCFCE7,stroke:#16A34A,stroke-width:1.5px,color:#14532D
    class Start,Channel,ImpCheck,Conflict,ManualOp trigger
    class ExpCall,SimSearch,MergeUpdate,InsertNew,ConfirmDel act
    class Ignore,Notify,CleanDone done
```

<div align="center"><b>图 14 个人长期记忆库管理功能活动图</b></div>

---

# 4 数据需求

## 4.1 静态数据

系统的持久化静态数据由**关系型数据库（通过 SQLAlchemy ORM 统一建模，本地默认使用 SQLite `leobuddy.db`，生产兼容 MySQL 8.0）**、**嵌入式向量数据库（ChromaDB 本地持久化目录 `./data/chroma_db`）**以及**本地文件存储目录（`./data/uploads` 与 `./data/mock`）**三部分组成。核心静态数据存储总览如表 11 所示。

<div align="center"><b>表 11 静态数据存储分类总览表</b></div>

| 数据类别 | 存储介质与表/集合名 | 核心内容说明 |
| :--- | :--- | :--- |
| 用户账户数据 | 关系表 `users` | 学号、昵称、密码哈希、学院专业、是否 Demo 预置账号等基础身份信息。 |
| 华农周课表数据 | 关系表 `courses` | 用户同步或导入的本学期课程明细（课程名、教室、星期、1~12节次、周次范围、单双周）。 |
| DDL 待办任务数据 | 关系表 `ddl_tasks` | 多源提取或手动创建的截止任务（标题、关联课程、截止时间、预估耗时、优先级、状态）。 |
| 智能排程时间块数据 | 关系表 `study_time_blocks` | AI 为 DDL 拆解分配的具体自习执行时段（起止时间、推荐自习地点、推荐理由、确认状态）。 |
| 个人长期记忆数据 | 关系表 `memories` + 向量集合 `user_memories_vec` | 三维分类个人记忆条目（基础画像/学习习惯/近期目标）、来源类型及语义检索向量。 |
| 知识库文档元数据 | 关系表 `kb_documents` + 本地目录 `./data/uploads/` | 公共校规文档与用户上传的个人培养方案 PDF/MD 元数据及原始文件。 |
| 双层知识库切片向量 | ChromaDB 集合 `public_campus_kb` / `user_private_kb` | 校本手册与个人文档的分块文本、Embedding 向量、所属用户 ID 与章节页码元数据。 |
| 对话会话与历史消息 | 关系表 `chat_sessions` / `chat_messages` | 多轮对话会话标题、消息正文、图片附件路径、工具调用记录及引用溯源 JSON。 |
| 华农标准 Mock 快照 | 静态文件 `./data/mock/hzau_demo_snapshot.json` | 预置华农标准作息时间表、典型专业课表及公共校规初始语料，支撑离线一键演示。 |

## 4.2 动态数据

系统运行期间在内存或缓存（本地内存字典 / Redis 双模缓存）中流转的临时动态数据如表 12 所示。

<div align="center"><b>表 12 动态数据及其生命周期表</b></div>

| 动态数据类别 | 生命周期 | 存储位置与结构示例 |
| :--- | :--- | :--- |
| 用户登录鉴权令牌上下文 | 单次登录有效期（默认 7 天） | JWT Bearer Token 载荷：`{sub: "2024317220001", role: "student", exp: 1797200000}` |
| LangGraph 智能体推理状态 | 单轮对话请求执行期间（1~30s） | `AgentState` 内存字典：保存消息栈、已注入记忆快照、待执行 MCP `tool_calls` 与中间观测结果 |
| SSE 流式输出事件队列 | 单次流式响应连接期间 | 异步生成器 `AsyncGenerator` 帧：`event: token / tool_status / citations / memory_updated` |
| 待确认智能排程草稿缓存 | 生成排程预览至用户确认前（TTL 30 分钟） | 内存/Redis 缓存键 `plan_draft:{user_id}:{plan_id}`，暂存尚未正式写入日历的候选 `StudyTimeBlock[]` |
| 教务临时同步会话凭证 | 单次课表在线拉取请求期间（≤ 10s，阅后即焚） | 请求内存变量 `cookie_header`，解析出课程列表后立即销毁，不写入磁盘日志 |

## 4.3 数据字典

### （1）数据流定义

系统核心业务数据流定义如表 13 所示。

<div align="center"><b>表 13 核心数据流定义表</b></div>

| 数据流名称 | 来源 | 去向 | 组成字段 | 处理逻辑 |
| :--- | :--- | :--- | :--- | :--- |
| 智能问答流式请求 | 前端对话页 | 智能体编排模块 | `session_id`, `prompt`, `image_url`, `use_private_kb` | 注入用户记忆 → 可选多模态识图 → MCP 双层向量检索 → SSE 流式返回回答与引用胶囊 |
| 个人文档入库流 | 前端上传组件 | MCP 文档入库工具 | `user_id`, `file_stream`, `filename`, `file_hash` | 校验格式大小与哈希去重 → 提取文本语义切片 → Embedding 写入 `user_private_kb` |
| 双模课表同步流 | 课表日程页 | `CampusAdapter` 工具 | `user_id`, `sync_mode`, `semester`, `cookie_str` | 在线抓取教务课表（失败自动降级读取本地 Mock 快照）→ 映射华农 1~12 节钟点 → 存入 `courses` 表 |
| 多源 DDL 排程请求 | 前端对话/日程页 | MCP 排程引擎 | `user_id`, `raw_text_or_img`, `week_courses`, `habit_memories` | 抽取 DDL 结构化要素 → 扫描课表空闲窗 → 结合记忆偏好打分拆块 → 输出排程预览与冲突预警 |
| 显隐记忆更新流 | 对话引擎 / 记忆页 | MCP 记忆服务 | `user_id`, `category`, `content`, `source_type` | 计算文本向量 → 检索已有相似记忆（≥0.85 覆盖合并，否则新增）→ 双写关系库与 ChromaDB |

### （2）数据存储定义

系统底层四类数据存储介质逻辑定义如表 14 所示。

<div align="center"><b>表 14 数据存储定义表</b></div>

| 存储名称 | 存储类型 | 结构与配置说明 |
| :--- | :--- | :--- |
| 核心业务关系库 | SQLite 3 / MySQL 8.0 | 通过 SQLAlchemy 2.0 统一映射 `users`, `courses`, `ddl_tasks`, `study_time_blocks`, `memories`, `kb_documents`, `chat_sessions`, `chat_messages` 共 8 张规范化关系表。 |
| 语义向量数据库 | ChromaDB（PersistentClient） | 包含 3 个持久化 Collection：`public_campus_kb`（公共校规）、`user_private_kb`（按 `user_id` 过滤的私有文档）、`user_memories_vec`（按 `user_id` 过滤的长期记忆）。 |
| 会话与排程缓存 | 内存 TTLCache / Redis 7 | 通过统一 `CacheBackend` 接口封装，本地黑客松默认使用线程安全 `TTLCache` 零依赖运行，配置 `REDIS_URL` 后自动切换 Redis。 |
| 原始文件存储区 | 本地文件系统 `./data/` | 按 `./data/uploads/{user_id}/` 隔离存放上传的 PDF/MD 文档及通知截图；`./data/mock/` 存放华农校本演示快照。 |

### （3）关键业务数据项定义

具有华农校本规则与业务枚举约束的核心数据项定义如表 15 所示。

<div align="center"><b>表 15 关键数据项定义表</b></div>

| 数据项名称 | 所属存储/数据流 | 类型 | 取值范围与校本规则说明 | 约束条件 |
| :--- | :--- | :--- | :--- | :--- |
| `section_start` / `section_end` | `courses` 表 | INT | 取值 `1 ~ 12`，对应华农每日 12 节课作息（1-4 上午，5-8 下午，9-12 晚上） | 非空，`1 <= start <= end <= 12` |
| `week_type` | `courses` 表 | ENUM | `'ALL'`（全周）、`'ODD'`（单周）、`'EVEN'`（双周） | 非空，默认 `'ALL'` |
| `sync_mode` | 课表同步请求 | ENUM | `'COOKIE'`（在线教务抓取）、`'MOCK'`（本地华农标准快照）、`'ICS'`（文件导入） | 非空，默认 `'MOCK'` |
| `priority` | `ddl_tasks` 表 | ENUM | `'HIGH'`（高优紧急）、`'MEDIUM'`（常规）、`'LOW'`（低优弹性） | 非空，默认 `'MEDIUM'` |
| `memory_category` | `memories` 表 | ENUM | `'PROFILE'`（基础画像）、`'HABIT'`（学习习惯）、`'GOAL'`（近期目标） | 非空 |
| `source_type` | `memories` 表 | ENUM | `'EXPLICIT'`（对话显式指令）、`'IMPLICIT'`（后台异步抽取）、`'MANUAL'`（记忆中心手动录入） | 非空 |

### （4）核心实体属性定义

#### 1. 用户实体（`users`）

<div align="center"><b>表 16 用户实体字段表</b></div>

| 属性名称 | 类型 | 说明 | 约束条件 |
| :--- | :--- | :--- | :--- |
| `user_id` | INT | 用户唯一内部主键 | 主键、自增、非空 |
| `student_no` | VARCHAR(20) | 华农学号（如 `2024317220001`） | 唯一索引、非空 |
| `username` | VARCHAR(50) | 用户昵称 | 非空 |
| `password_hash` | VARCHAR(128) | Bcrypt 加密密码哈希 | 非空 |
| `college` | VARCHAR(64) | 所属学院（如“信息学院”） | 可为空 |
| `major_grade` | VARCHAR(64) | 专业与年级（如“软件工程2024级”） | 可为空 |
| `is_demo` | BOOLEAN | 是否为黑客松一键体验预置账号 | 非空，默认 `false` |
| `created_at` | DATETIME | 注册/初始化时间 | 默认 `CURRENT_TIMESTAMP` |

#### 2. 课程课表实体（`courses`）

<div align="center"><b>表 17 课程课表实体字段表</b></div>

| 属性名称 | 类型 | 说明 | 约束条件 |
| :--- | :--- | :--- | :--- |
| `course_id` | INT | 课程记录唯一标识 | 主键、自增、非空 |
| `user_id` | INT | 所属学生用户 ID | 外键关联 `users.user_id`、非空 |
| `course_name` | VARCHAR(100) | 课程名称（如“软件工程”） | 非空 |
| `teacher` | VARCHAR(50) | 任课教师姓名 | 可为空 |
| `location` | VARCHAR(100) | 上课教学楼与教室（如“三综 A305”） | 可为空 |
| `day_of_week` | INT | 星期几（`1` 周一 ~ `7` 周日） | 非空，`1~7` |
| `section_start` | INT | 起始节次（`1~12`） | 非空 |
| `section_end` | INT | 结束节次（`1~12`） | 非空 |
| `start_week` | INT | 起始教学周（`1~20`） | 非空，默认 `1` |
| `end_week` | INT | 结束教学周（`1~20`） | 非空，默认 `18` |
| `week_type` | VARCHAR(10) | 单双周类型（`ALL`/`ODD`/`EVEN`） | 非空，默认 `'ALL'` |
| `semester` | VARCHAR(20) | 学期标识（如 `2026-2027-1`） | 非空 |

#### 3. DDL 待办与排程时间块实体（`ddl_tasks` & `study_time_blocks`）

<div align="center"><b>表 18 DDL 待办实体字段表（`ddl_tasks`）</b></div>

| 属性名称 | 类型 | 说明 | 约束条件 |
| :--- | :--- | :--- | :--- |
| `task_id` | INT | 待办任务唯一标识 | 主键、自增、非空 |
| `user_id` | INT | 所属用户 ID | 外键关联 `users.user_id`、非空 |
| `title` | VARCHAR(150) | 待办任务标题 | 非空 |
| `course_name` | VARCHAR(100) | 关联课程名称 | 可为空 |
| `description` | TEXT | 原始通知摘要或任务备注 | 可为空 |
| `deadline` | DATETIME | 精确截止日期时间 | 非空、索引 |
| `estimated_minutes` | INT | 预估需要投入的总分钟数 | 非空，默认 `60` |
| `priority` | VARCHAR(16) | 优先级（`HIGH`/`MEDIUM`/`LOW`） | 非空，默认 `'MEDIUM'` |
| `status` | VARCHAR(16) | 状态（`TODO`/`SCHEDULED`/`DONE`/`OVERDUE`） | 非空，默认 `'TODO'` |
| `source_type` | VARCHAR(20) | 来源（`CHAT_TEXT`/`IMAGE_OCR`/`MANUAL`） | 非空，默认 `'CHAT_TEXT'` |
| `created_at` | DATETIME | 创建时间 | 默认 `CURRENT_TIMESTAMP` |

<div align="center"><b>表 19 智能排程时间块实体字段表（`study_time_blocks`）</b></div>

| 属性名称 | 类型 | 说明 | 约束条件 |
| :--- | :--- | :--- | :--- |
| `block_id` | INT | 学习时间块唯一标识 | 主键、自增、非空 |
| `task_id` | INT | 关联的父级 DDL 任务 ID | 外键关联 `ddl_tasks.task_id`（级联删除） |
| `user_id` | INT | 所属用户 ID | 外键关联 `users.user_id`、非空 |
| `sub_title` | VARCHAR(150) | 拆解子阶段名称（如“阶段1：完成用例建模”） | 非空 |
| `start_time` | DATETIME | 排程开始时间 | 非空、索引 |
| `end_time` | DATETIME | 排程结束时间 | 非空、`end_time > start_time` |
| `suggested_location` | VARCHAR(64) | 结合记忆推荐的自习地点（如“第三综合楼”） | 可为空 |
| `plan_reason` | VARCHAR(255) | AI 排程推荐理由说明 | 可为空 |
| `block_status` | VARCHAR(16) | 状态（`CONFIRMED`/`COMPLETED`/`SKIPPED`） | 非空，默认 `'CONFIRMED'` |

#### 4. 个人长期记忆实体（`memories`）

<div align="center"><b>表 20 个人记忆实体字段表</b></div>

| 属性名称 | 类型 | 说明 | 约束条件 |
| :--- | :--- | :--- | :--- |
| `memory_id` | INT | 记忆条目唯一标识 | 主键、自增、非空 |
| `user_id` | INT | 所属用户 ID | 外键关联 `users.user_id`、非空 |
| `category` | VARCHAR(20) | 记忆分类（`PROFILE`/`HABIT`/`GOAL`） | 非空、索引 |
| `content` | VARCHAR(500) | 记忆事实规范化表述（≤ 200 汉字） | 非空 |
| `source_type` | VARCHAR(20) | 来源（`EXPLICIT`/`IMPLICIT`/`MANUAL`） | 非空 |
| `vector_id` | VARCHAR(64) | 对应 ChromaDB 中的向量记录 UUID | 唯一、非空 |
| `updated_at` | DATETIME | 最后更新/强化时间 | 默认 `CURRENT_TIMESTAMP` |

#### 5. 知识库文档与对话会话实体（`kb_documents`, `chat_sessions`, `chat_messages`）

<div align="center"><b>表 21 知识库文档与会话消息实体字段简表</b></div>

| 表名 | 属性名称 | 类型 | 说明 | 约束条件 |
| :--- | :--- | :--- | :--- | :--- |
| `kb_documents` | `doc_id` | VARCHAR(36) | 文档 UUID | 主键、非空 |
| `kb_documents` | `user_id` | INT | 归属用户（`NULL` 表示全校公共知识库） | 可为空、外键关联 `users.user_id` |
| `kb_documents` | `doc_name` | VARCHAR(200) | 文档标题/原始文件名 | 非空 |
| `kb_documents` | `file_hash` | VARCHAR(64) | 文件 SHA-256 哈希值（防重复入库） | 非空、索引 |
| `kb_documents` | `chunk_count` | INT | 切分入库的向量块数量 | 默认 `0` |
| `kb_documents` | `status` | VARCHAR(20) | 状态（`PROCESSING`/`READY`/`FAILED`） | 非空 |
| `chat_sessions` | `session_id` | VARCHAR(36) | 会话 UUID | 主键、非空 |
| `chat_sessions` | `user_id` | INT | 所属用户 ID | 外键关联 `users.user_id`、非空 |
| `chat_sessions` | `title` | VARCHAR(100) | 会话自动摘要标题 | 非空 |
| `chat_messages` | `msg_id` | INT | 消息自增主键 | 主键、自增 |
| `chat_messages` | `session_id` | VARCHAR(36) | 所属会话 UUID | 外键关联 `chat_sessions.session_id` |
| `chat_messages` | `role` | VARCHAR(16) | 角色（`user`/`assistant`/`tool`） | 非空 |
| `chat_messages` | `content` | TEXT | 消息文本内容 | 非空 |
| `chat_messages` | `citations_json` | JSON | 引用溯源列表及工具调用轨迹 | 可为空 |

#### 关系定义补充
- **用户 - 课程（1:N）**：一个学生拥有多门本学期课程记录，每条课程记录归属唯一用户。
- **用户 - DDL 任务（1:N）**：一个学生可创建多个 DDL 任务；**DDL 任务 - 排程时间块（1:N）**：一个复杂 DDL 任务可拆解为多个不重叠的学习时间块。
- **用户 - 个人记忆（1:N）**：一个学生拥有多条分类长期记忆，按 `user_id` 严格隔离。
- **用户 - 知识库文档（1:N）**：一个学生可上传多份私有文档，公共校规文档对全体学生只读共享。
- **用户 - 会话（1:N） & 会话 - 消息（1:N）**：一个学生可发起多个对话会话，每个会话包含有序的多条历史消息。

## 4.4 数据库描述

系统关系数据库概念模型 E-R 图如图 15 所示。

```mermaid
erDiagram
    USERS ||--o{ COURSES : "拥有课表"
    USERS ||--o{ DDL_TASKS : "管理待办"
    DDL_TASKS ||--o{ STUDY_TIME_BLOCKS : "拆解排程"
    USERS ||--o{ MEMORIES : "沉淀记忆"
    USERS ||--o{ KB_DOCUMENTS : "上传私有文档"
    USERS ||--o{ CHAT_SESSIONS : "发起会话"
    CHAT_SESSIONS ||--o{ CHAT_MESSAGES : "包含消息"

    USERS {
        int user_id PK "用户主键"
        string student_no UK "华农学号"
        string username "昵称"
        string college "学院"
        string major_grade "专业年级"
        boolean is_demo "是否Demo账号"
    }

    COURSES {
        int course_id PK "课程主键"
        int user_id FK "所属用户"
        string course_name "课程名称"
        string location "上课教室"
        int day_of_week "星期1-7"
        int section_start "起始节次1-12"
        int section_end "结束节次1-12"
        string week_type "ALL_ODD_EVEN"
    }

    DDL_TASKS {
        int task_id PK "任务主键"
        int user_id FK "所属用户"
        string title "任务标题"
        string course_name "关联课程"
        datetime deadline "截止时间"
        int estimated_minutes "预估分钟数"
        string priority "HIGH_MED_LOW"
        string status "任务状态"
    }

    STUDY_TIME_BLOCKS {
        int block_id PK "时间块主键"
        int task_id FK "所属DDL任务"
        int user_id FK "所属用户"
        string sub_title "子阶段标题"
        datetime start_time "开始时间"
        datetime end_time "结束时间"
        string suggested_location "推荐自习地点"
    }

    MEMORIES {
        int memory_id PK "记忆主键"
        int user_id FK "所属用户"
        string category "PROFILE_HABIT_GOAL"
        string content "记忆内容"
        string source_type "EXPLICIT_IMPLICIT_MANUAL"
        string vector_id UK "向量库UUID"
    }

    KB_DOCUMENTS {
        string doc_id PK "文档UUID"
        int user_id FK "归属用户或公共NULL"
        string doc_name "文档名称"
        string file_hash "SHA256哈希"
        int chunk_count "向量切片数"
        string status "解析状态"
    }

    CHAT_SESSIONS {
        string session_id PK "会话UUID"
        int user_id FK "所属用户"
        string title "会话标题"
    }

    CHAT_MESSAGES {
        int msg_id PK "消息主键"
        string session_id FK "所属会话"
        string role "消息角色"
        text content "消息正文"
        json citations_json "溯源与工具记录"
    }
```

<div align="center"><b>图 15 LeoBuddy 数据库概念模型 E-R 图</b></div>

---

# 5 性能需求

## 5.1 数据精度

1. **时间与华农节次映射精度**
   - 课表节次（`1~12` 节）与具体钟点时间换算精度精确至 **1 分钟**（如第 1 节 `08:00-08:45`，第 2 节 `08:55-09:40` 等，严格对齐华中农业大学官方作息表）；
   - 多源 DDL 时间戳解析精度精确至 **分钟（`YYYY-MM-DD HH:mm`）**，相对时间表达（如“下周五晚十点”）基于服务器东八区（`UTC+8`）当前校历周次换算误差为 **0**。
2. **排程冲突检测与检索阈值精度**
   - 排程时间块区间重叠判定采用半开区间 `[start_time, end_time)` 秒级比对，冲突漏检率必须为 **0%**；
   - 向量检索余弦相似度计算采用 32 位浮点数（`float32`），RAG 防幻觉相似度截断阈值精确到小数点后两位（默认 `0.65`），记忆去重合并阈值默认 `0.85`。

## 5.2 时间特性

系统各关键交互场景的时间响应约束及工程实现策略如表 22 所示。

<div align="center"><b>表 22 系统时间特性标准表</b></div>

| 对象交互场景 | 时间特性约束 | 工程实现策略 |
| :--- | :--- | :--- |
| AI 对话首字响应时间（TTFT，不含外部模型冷启动） | ≤ **1.5s**（纯对话） / ≤ **3.0s**（含本地 RAG 检索） | FastAPI `StreamingResponse` (SSE) 异步非阻塞流 + 本地嵌入式 ChromaDB 内存索引加速 |
| 双层知识库向量检索耗时（`campus_rag_search`） | ≤ **300ms**（单次 Top-4 检索） | ChromaDB HNSW 近似最近邻索引 + `user_id` 元数据预过滤 |
| 本地课表同步与周视图加载 | ≤ **500ms** | 本地 Mock 快照预热缓存 + 前端按周计算虚拟渲染 |
| AI 智能排程算法计算耗时（不含 LLM 抽取耗时） | ≤ **500ms** | 纯 Python 时间窗口扫描与启发式偏好打分算法在 MCP 工具内本地完成 |
| 记忆中心列表查询、新增、编辑与遗忘删除 | ≤ **300ms** | SQLite/MySQL 索引查询 + 单条向量按 `vector_id` O(1) 定点更新/删除 |
| 个人文档（≤ 5MB PDF/MD）解析与向量化入库 | ≤ **8.0s** | PyMuPDF 高速文本提取 + 批量（Batch）Embedding 接口并发请求 |

## 5.3 灵活性

1. **大模型与多模态底座热切换灵活性**：系统所有推理与向量化请求均封装在标准 OpenAI 兼容客户端下，仅需修改环境变量（`LLM_BASE_URL`、`LLM_MODEL`、`VLM_MODEL`）即可在不改动一行代码的情况下，自由切换 DeepSeek、通义千问、GPT-4o 或本地离线 Ollama 模型。
2. **MCP 工具热插拔扩展能力**：得益于后端（MCP Client）与工具库（MCP Server）的标准协议解耦，后续若需新增“狮山食堂导览”“校车实时查询”等新工具，工具库同学只需在 MCP Server 中新增 `@mcp.tool()` 函数，智能体启动时即可通过 `list_tools()` 自动发现并具备调用能力。
3. **双模数据源与多环境存储自适应**：开发与黑客松离线演示时无需安装 MySQL/Redis 即可依靠 `SQLite + 嵌入式 ChromaDB + 本地内存缓存 + CampusAdapter Mock 模式` 秒级启动；上线校园服务器时仅需切换连接串即可平滑升级至 `MySQL 8.0 + Redis` 生产环境。
4. **一套代码三端同构扩展灵活性**：客户端基于 Flutter 响应式断点和内存字节流 I/O 设计，Web 网页端验收完成后无需重写界面逻辑即可一键打包生成 Android `.apk` 与 iOS 应用工程。

---

# 6 运行需求

## 6.1 用户界面

系统客户端采用 Flutter Material 3 响应式多 Tab 导航架构（桌面/平板宽屏自动采用侧边 `NavigationRail`，手机窄屏自动切换底部 `NavigationBar`），一套代码兼容 Web 浏览器、Android 与 iOS 原生应用。遵循第 3.2 节三大核心功能的陈述逻辑，系统共包含 4 个核心用户界面，具体界面功能、输入与输出定义如表 23 所示（具体界面原型线框设计图详见《LeoBuddy 软件概要设计说明书》第 3.1 节）。

<div align="center"><b>表 23 系统用户界面需求设计表</b></div>

| 界面名称 | 功能描述 | 接收的输入数据 | 界面输出数据 |
| :--- | :--- | :--- | :--- |
| **1. 登录与 Demo 角色体验界面** | 提供华农学号+密码登录入口，以及专为黑客松评委/测试设计的“一键以华农信科院大三学生身份体验”快捷入口。 | 学号、密码，或点击选择预置 Demo 角色按钮。 | 登录状态提示、JWT 会话凭证、跳转进入主工作台并自动加载该角色课表与初始记忆。 |
| **2. AI 对话助手界面（Tab 1）** | 系统核心交互入口（对应 3.2.1 问答及 3.2.2/3.2.3 对话态操作）。支持多轮会话切换、发送文字/粘贴群通知、上传个人培养方案文档（PDF/MD）与通知截图、快捷指令提问。 | 自然语言提问文本、群通知文本、上传的知识文档文件、上传的通知/课表图片、排程预览卡片上的“一键采纳”点击事件。 | SSE 流式回答正文、MCP 工具执行过程折叠卡片、底部可展开的【政策原文引用胶囊】、【AI 智能排程预览卡片】以及气泡旁“✨ 已更新记忆”微提示角标。 |
| **3. 课表与日程中心界面（Tab 2）** | 可视化管理学业时间（对应 3.2.2）。左侧/主体展示华农 7 天 × 12 节网格周课表（叠加显示已确认的 AI 自习时间块），右侧/下方展示按紧急度排序的 DDL 倒计时清单及课表同步入口。 | 教学周切换选择、课表同步模式选择（在线 Cookie / 本地 Mock 快照）、手动新增/完成/编辑 DDL 表单操作。 | 7×12 节彩色课程与自习排程时间块网格、DDL 剩余时间倒计时标签、时间冲突与临期高亮预警横幅、同步结果反馈提示。 |
| **4. 个人记忆中心界面（Tab 3）** | 透明化管理智能体长期记忆（对应 3.2.3）。按“基础画像、学习习惯、近期目标”三维分类展示记忆卡片墙，支持搜索、新增、编辑修正与一键遗忘。 | 分类筛选标签、搜索关键词、新增/编辑记忆表单文本与分类、单条“遗忘”点击或“清空全部记忆”二次确认指令。 | 分类统计数字、带来源角标（对话提取/手动添加）与更新时间的记忆卡片列表、操作成功或清空确认反馈。 |

## 6.2 软件接口

1. **客户端运行软件环境**
   - Web 网页端：Chrome 110+、Edge 110+、Firefox 115+ 或 Safari 16+（支持 Flutter CanvasKit / WebAssembly 渲染）；
   - 原生移动应用端：Android 8.0（API Level 26）及以上、iOS 14.0 及以上。
2. **服务端与构建软件环境**
   - 操作系统：Linux（Ubuntu 22.04+ / Arch Linux）、macOS 或 Windows 11（WSL2）；
   - 运行时与核心框架：Python 3.11+、FastAPI 0.115+、LangGraph 0.3+、FastMCP、Flutter SDK 3.24+（Dart 3.5+）。
3. **外部与跨模块软件接口**
   - **OpenAI 兼容大模型网关接口**：通过 HTTPS RESTful JSON 协议调用 `/v1/chat/completions`（支持文本流式输出、Function Calling 与 Vision 图像输入）及 `/v1/embeddings`（文本向量化）；
   - **MCP 标准通信接口**：后端 `MCPClient` 与工具库 `MCPServer` 之间基于 JSON-RPC 2.0 规范（支持本地 `stdio` 标准输入输出管道或 `Streamable HTTP` 传输）交互工具定义与执行结果；
   - **校园教务与文档解析接口**：`CampusAdapter` 通过 HTTP/HTTPS 请求解析华农教务课表 HTML/JSON（离线自动切换本地 JSON 快照）；文档解析调用 `PyMuPDF (fitz)` 提取 PDF 文本层。

## 6.3 硬件接口

1. **客户端硬件接口**
   - 支持通过电脑本地文件系统选择器或手机系统相册/摄像头接口上传课程通知截图、表格照片与个人培养方案文档；支持标准键盘鼠标与触控屏手势交互。
2. **服务端硬件环境要求**
   - **云端 API 模式（推荐轻量模式）**：双核 CPU、4GB 及以上内存、10GB 可用磁盘空间即可流畅运行前后端、MCP 工具库与嵌入式 ChromaDB；
   - **纯本地 Ollama 离线推理模式（可选）**：建议配备 16GB 及以上内存及支持 CUDA 的 GPU（显存 ≥ 8GB）以保障本地 7B 模型流式生成速率。

---

# 7 其他需求

## 7.1 验收标准

系统完成开发后，需满足如表 24 所示的功能与非功能验收标准（与第 3 章三大功能需求及第 5 章性能指标一一对应）。

<div align="center"><b>表 24 LeoBuddy 系统项目验收标准表</b></div>

| 对应功能编号 | 验收功能模块 | 测试输入动作 | 预期验收输出标准 |
| :--- | :--- | :--- | :--- |
| **F1.1** | 公共校规问答与溯源 | 在对话页提问“华农本科生缓考申请需要什么条件和流程？” | 3 秒内开始流式输出准确流程，且回答底部展示命中的《华中农业大学本科生手册》具体章节与原文摘录卡片；提问完全无关的虚假校规时明确拒答不编造。 |
| **F1.2** | 私有文档上传与问答 | 上传一份《软件工程培养方案.pdf》后提问其中的专业选修学分要求 | 8 秒内提示文档切片入库成功，提问后准确检索出该私有 PDF 中的学分数字并标注来源文件名与页码，且其他账号无法检索到该私有文档。 |
| **F1.3** | 多模态通知图片问答 | 上传一张包含竞赛或选课时间表的通知海报截图并提问截止节点 | 视觉模型准确提取图内关键时间与要求并给出结构化回答。 |
| **F2.1** | 双模华农课表同步 | 在课表页点击“加载华农标准课表快照”（或输入无效教务 Cookie 测试降级） | 500ms 内完成 1~12 节周课表加载并正确渲染教室与单双周；输入无效 Cookie 时友好提示并支持一键无缝降级到 Mock 快照，系统不崩溃。 |
| **F2.2** | 多源 DDL 自动提取 | 在对话页直接粘贴一段课程群作业通知文本 | 准确提取出任务标题、关联课程、精确截止时间与优先级，无需人工逐项填表。 |
| **F2.3** | 偏好感知智能排程与冲突预警 | 在记忆库含有“不喜欢早八课后自习、习惯晚间去三综”前提下请求为 4 小时大作业排程 | 生成的子任务时间块与现有固定课程 0 冲突，主动避开早八后时段并推荐“第三综合楼”，附带可解释推荐理由；点击“一键采纳”后正确渲染至课表日历。 |
| **F3.1** | 显隐双通道记忆沉淀 | 显式发送“记住我周四晚有英语角”；以及普通对话中提及“我是信科院大三学生” | 显式指令当轮即调用工具确认记住；普通对话正常回复后，后台异步完成画像提炼并在界面浮现“✨ 已更新记忆”提示。 |
| **F3.2 & F3.3** | 记忆中心分类编辑与一键遗忘 | 进入“个人记忆中心”修改某条习惯，随后点击另一条记忆的“遗忘”按钮 | 记忆列表按“基础画像/学习习惯/近期目标”正确归类；修改即时生效；点击遗忘后该记忆从列表与向量库彻底清除，后续对话不再引用该已删记忆。 |

## 7.2 质量属性

系统的关键软件质量属性要求如表 25 所示。

<div align="center"><b>表 25 系统软件质量属性要求表</b></div>

| 质量属性维度 | 具体工程要求 |
| :--- | :--- |
| **可用性（Usability）** | 提供“一键 Demo 角色体验”，新用户从打开网页到完成首次校规提问或智能排程不超过 3 次点击；流式输出过程实时展示工具调用状态，杜绝白屏等待焦虑。 |
| **可靠性与容错性（Reliability）** | 外部教务不可达时由 `CampusAdapter` 100% 兜底切换本地快照；大模型偶发超时具备自动重试与原文摘录降级返回机制；异步记忆提取异常与主对话线程完全隔离。 |
| **安全性与隐私性（Security）** | 接口采用 JWT 令牌校验，`courses`、`ddl_tasks`、`memories` 与 `user_private_kb` 均强制绑定 `user_id` 过滤，严禁跨用户越权访问；支持个人记忆物理级一键清除。 |
| **可维护性与可扩展性（Maintainability）** | 严格按前端（`frontend/`）、后端编排（`backend/`）、MCP 工具库（`mcp_server/`）、测试集（`tests/`）四目录物理隔离，模块间通过 Pydantic 强类型模型与 MCP JSON Schema 通信，耦合度极低。 |
| **可移植性（Portability）** | 基于 Flutter 实现一套 Dart 代码同时输出 Web 网页端、Android 原生安装包（APK）与 iOS 应用；后端默认支持零外部中间件的本地一键启动（SQLite + 嵌入式 ChromaDB），同时提供标准配置平滑迁移至 Linux 容器化生产环境。 |
