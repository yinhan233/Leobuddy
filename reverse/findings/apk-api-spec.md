# 「狮山有你」Android 客户端接口分析规范

本文档基于客户端安装包 `lion.android`（`versionName: 0.2.4`）静态分析整理，用于指导个人校园生活代理服务的标准化接口实现。

## 1. 基础环境与网络前提

- **Base URL**：`https://lion.hzau.edu.cn/app/v2`
- **客户端标识**：未强制校验自定义 `User-Agent` 或请求签名头，底层使用标准 `OkHttpClient`（`Content-Type: application/json; charset=utf-8`）。
- **连通性限制**：应用启动及登录前会请求 `GET https://lion.hzau.edu.cn/port`（6 秒超时）。若校外网络无法直连，需在校园网或校内 VPN 环境下发起调用。

---

## 2. 通用响应结构与状态码

所有 `/app/v2/*` 接口均返回 JSON，由 `ApiResp` 解析：

```json
{
  "code": 2,
  "msg": "操作描述",
  "token": "可选：部分教务接口返回的新 jwxtToken",
  "data": {}
}
```

### 状态码定义

| `code` | 含义 | 处理策略 |
| --- | --- | --- |
| `2` | 成功 | 读取 `data`；若顶层 `token` 非空，更新本地 `jwxtToken` |
| `5` | 业务失败 | 读取 `msg` 提示错误 |
| `22` | 触发短信二次验证（MFA） | 从 `data` 提取 `sessionId` 与 `phone`，进入短信验证流程 |
| `23` | `portalToken` 过期 | 清空 `jwxtToken`，重新调用 `/bind` 刷新 `portalToken` 后重试一次 |

---

## 3. 登录认证与会话机制

### 3.1 密码 RSA 加密规则

登录接口中的 `password` 字段必须经过 RSA 公钥加密：

- **算法变换**：`RSA/ECB/PKCS1Padding`
- **明文编码**：UTF-8 字节数组
- **密文格式**：`Base64(ciphertext)`（无换行模式 `NO_WRAP`）后拼接固定后缀 `_RSA`

客户端内置 PEM 公钥：

```text
-----BEGIN PUBLIC KEY-----
MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQC4juOc5iyP+n1xZCtEtT4lZNeZ
9UsFMla+t/+wIEx62Kwej7fiMZq04XfeS9yJQ1yTIT+08xezGGOo06H9OeKXy4et
WZ/tRqrSp8Qv/IOJO+RxgcarrZqdSKZaoygscePqWaZzWv0z26vkY43z5tdm7MSC
CAwbgL5zteyGGD5gmQIDAQAB
-----END PUBLIC KEY-----
```

### 3.2 账号登录（绑定）

- **Endpoint**：`POST /bind`
- **请求体**：
  ```json
  {
    "username": "<学号>",
    "password": "<Base64(RSA_PKCS1(明文密码))>_RSA",
    "type": 1
  }
  ```
- **响应（`code == 2`）**：
  - `data.portalToken`（`string`）：统一身份认证会话令牌
  - `data.expireAt`（`long`）：过期时间戳
- **响应（`code == 22`，需 MFA）**：
  - `data.sessionId`（`string`）：二次验证会话 ID
  - `data.phone`（`string`）：脱敏手机号

### 3.3 MFA 发送短信验证码

- **Endpoint**：`POST /sendCode`
- **请求体**：
  ```json
  {
    "sessionId": "<sessionId>"
  }
  ```

### 3.4 MFA 提交短信验证码

- **Endpoint**：`POST /submitCode`
- **请求体**：
  ```json
  {
    "sessionId": "<sessionId>",
    "smsCode": "<6位短信验证码>"
  }
  ```
- **响应（`code == 2`）**：同 `/bind` 成功结构，返回 `data.portalToken` 与 `data.expireAt`。

### 3.5 注销会话

- **Endpoint**：`POST /revoke`
- **请求体**：
  ```json
  {
    "username": "<学号>",
    "portalToken": "<portalToken>"
  }
  ```

### 3.6 需要登录态接口的自动续期逻辑（`JwxtClient`）

1. 检查本地是否存在有效 `portalToken`，为空则先触发 `/bind` 获取；
2. 发起 `POST` 请求，携带 `portalToken`（教务类接口额外携带 `jwxtToken`）；
3. 若响应顶层 `token` 非空，则持久化覆盖本地 `jwxtToken`；
4. 若响应 `code == 23`（`portalToken` 过期），清空 `jwxtToken`，重新调用 `/bind` 刷新 `portalToken`（30 秒内有防抖锁），随后置空 `jwxtToken` 重试原请求；
5. 若刷新遇到 `code == 22`（需短信验证）或重试仍返回 `23`，则终止自动恢复并要求重新交互登录。

---

## 4. 业务接口明细

### 4.1 成绩查询

- **Endpoint**：`POST /score`
- **认证要求**：需要 `portalToken` + `jwxtToken`
- **请求体**：
  ```json
  {
    "xnm": "2025",
    "xqm": "1",
    "username": "<学号>",
    "yhm": "<学号>",
    "portalToken": "<portalToken>",
    "jwxtToken": "<jwxtToken>"
  }
  ```
  - `xnm`：学年起始年（如 `"2025"` 表示 2025-2026 学年；`"0"` 表示全部学年）
  - `xqm`：学期编号（`"0"` 全部学期，`"1"` 第1学期，`"2"` 第2学期）
- **响应 `data`（`ScoreModel[]`）**：
  - `kcmc`：课程名称
  - `kcxzmc`：课程性质名称（如必修/选修）
  - `kcgsmc`：课程归属名称
  - `xf`：学分
  - `cj`：成绩（含等级制文本）
  - `bfzcj`：百分制成绩
  - `jd`：绩点
  - `khfsmc`：考核方式
  - `xnmmc`：学年名称
  - `xqmmc`：学期名称
  - `xm` / `xh` / `bj`：姓名 / 学号 / 班级
  - `detail`：成绩明细文本

### 4.2 考试安排查询

- **Endpoint**：`POST /exam`
- **认证要求**：需要 `portalToken` + `jwxtToken`
- **请求体**：同 `/score`（字段 `xnm`, `xqm`, `username`, `yhm`, `portalToken`, `jwxtToken`）。
- **响应 `data`（`ExamModel[]`）**：
  - `kcmc`：课程名称
  - `ksmc`：考试名称
  - `kssj`：考试时间
  - `cdmc`：考试地点/考场名称
  - `zwh`：座位号
  - `xm` / `xh` / `bj`：姓名 / 学号 / 班级

### 4.3 课表查询

- **Endpoint**：`POST /timetable`
- **认证要求**：需要 `portalToken` + `jwxtToken`
- **请求体**：
  ```json
  {
    "year": "2026",
    "term": "1",
    "username": "<学号>",
    "yhm": "<学号>",
    "portalToken": "<portalToken>",
    "jwxtToken": "<jwxtToken>"
  }
  ```
  - `year`：客户端以当前年份生成（`月份 >= 9` 时取 `当前年 + 1`，否则取 `当前年`；如 2025-2026 学年对应 `"2026"`）
  - `term`：`"1"` 或 `"2"`
- **响应 `data`（`TimetableResp`）**：
  - `startDate`（`string`）：开学日期
  - `loadTime`（`long`）：加载时间戳
  - `timetableModels`（`TimetableModel[]`）：已排课课程列表（`name`, `teacher`, `room`, `day`, `start`, `step`, `weeks`, `weekList`, `time`, `term`, `major`, `type`）
  - `others`（`TimetableModel[]`）：未排定时间的课程列表

### 4.4 南湖跑（校园跑）统计查询

- **Endpoint**：`POST /southlake`
- **认证要求**：需要 `portalToken`
- **请求体**：
  ```json
  {
    "username": "<学号>",
    "portalToken": "<portalToken>"
  }
  ```
- **响应 `data`（`SouthLakeModel`）**：
  - `name`（`string`）：姓名
  - `schoolId`（`string`）：学号
  - `college`（`string`）：学院
  - `className`（`string`）：班级
  - `items`（`SouthLakeModel.Item[]`）：各学期记录汇总
    - `term`：学期
    - `num`：总次数/有效次数
    - `concession`：让步次数
    - `noConcession`：非让步次数
    - `plus`：附加次数

### 4.5 寝室电量查询

#### 获取寝室列表
- **Endpoint**：`GET /power/rooms`
- **Query 参数**：
  - `buildName`：楼栋名称，取值范围：
    - 博园：`博01栋` ~ `博11栋`、`博12栋A`、`博12栋B`、`博12栋C`、`博13栋` ~ `博15栋`
    - 荟园：`荟01栋` ~ `荟20栋`、`荟21栋A`、`荟21栋B`
  - `floorName`：`1楼` ~ `6楼`
- **响应 `data`（`PowerRoomModel[]`）**：`[{ "value": "<roomCode>", "text": "<roomName>" }]`

#### 查询指定寝室电量
- **Endpoint**：`POST /power/value`
- **认证要求**：需要 `portalToken`
- **请求体**：
  ```json
  {
    "code": "<roomCode>",
    "username": "<学号>",
    "portalToken": "<portalToken>"
  }
  ```
- **响应 `data`（`PowerModel`）**：
  - `code`：房间代码
  - `name`：房间名称
  - `value`（`double`）：剩余电量
  - `lastTime`（`string`）：抄表/更新时间

### 4.6 空教室查询

- **Endpoint**：`GET /freeroom`
- **Query 参数**：
  - `dateStr`：日期字符串，格式 `yyyy-MM-dd`
  - `siteName`：教学楼楼层标识
    - 一教 / 二教：`一教1` ~ `一教5`、`二教1` ~ `二教5`
    - 三教 / 四教：`三教A1` ~ `三教C5`、`四教A1` ~ `四教C5`
- **响应 `data`（`int[][]`）**：二维整型矩阵
  - 行索引 `i` 对应教室号：`floor * 100 + i + 1`（例如 1 楼第 0 行为 `101`）
  - 列索引 `0..4` 依次对应：`1~2节`、`3~4节`、`5~6节`、`7~8节`、`9~11节`

### 4.7 图书馆馆藏检索与详情

#### 检索图书
- **Endpoint**：`GET /library/books`
- **Query 参数**：
  - `kw`：搜索关键词
  - `searchType`：`wrd`（全部/关键词）、`wti`（书名）、`wau`（作者）
  - `page`：页码（整数字符串）
- **响应 `data`（`BookListModel`）**：`page`、`totalCnt`、`bookList`（`name`, `author`, `publish`, `rd`, `no`）

#### 图书馆藏详情
- **Endpoint**：`GET /library/detail`
- **Query 参数**：`rd`、`no`（来自列表项）
- **响应 `data`（`BookDetailModel`）**：`title`, `author`, `publisher`, `isbn`, `classification`, `authorInfo`, `bookInfo`, `siteList`（`location`, `room`, `number`, `status`）

### 4.8 蹭课查询与其他辅助接口

| 功能 | 方法与路径 | 参数 | 返回模型 |
| --- | --- | --- | --- |
| 蹭课搜索 | `GET /rub/courses` | `keyword` | `RubCourseModel[]` |
| 蹭课详情 | `GET /rub/detail` | `classCode` | `RubDetailModel` |
| 指南列表 | `GET /guide/list` | 无 | `GuideModel[]` |
| 指南详情 | `GET /guide/detail` | `id` | `GuideModel` |
| 社团列表 | `GET /club/list` | 无 | `ClubModel[][]` |
| 社团详情 | `GET /club/detail` | `id` | `ClubModel` |
| 首页轮播图 | `GET /nav/imgs` | `schoolId`, `platform=APP-android` | `NavImg[]` |
| 版本更新 | `POST /update` | `{"versionCode": <long>}` | `AppUpdateResp` |

---

## 5. 当前范围评估与后续小程序补充计划

1. **已覆盖能力**：统一认证登录（含短信 MFA）、自动续期、成绩查询、考试安排、课表查询、南湖跑学期统计查询、寝室电量查询、空教室查询、图书馆检索。
2. **未在当前 APK 中暴露的能力**：
   - 南湖跑单次打卡流水/轨迹明细及运动规则详情；
   - 校园卡余额与消费账单；
   - 选课/退课/评教等写操作。
3. **后续扩展路线**：如需上述未覆盖能力，可将「狮山有你」微信小程序包（`.wxapkg`）放入 `reverse/wxapkg/`（已在 `.gitignore` 中忽略）进行解包分析，补充对应接口规范。
