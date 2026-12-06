# 华中农业大学信息门户及下级应用接口规范

本文档整理自华中农业大学统一信息门户（`https://portal-paas.hzau.edu.cn/main.html#/Index`）及其下级应用菜单，涵盖健康云体测、请假、网费/电费/学费/一卡通、智慧场馆预约、智慧校巴、充电桩、校园维修、公寓服务与本研一体化教务等能力。

---

## 1. 统一身份认证（CAS SSO）与信息门户

### 1.1 CAS 登录认证流程
- **登录页**：`GET https://cas-paas.hzau.edu.cn/cas/login?service=<urlencoded_target>`
  - 从 `#fm1` 表单提取隐藏字段 `execution`（及其他默认字段 `currentMenu=1`、`failN=-1`、`_eventId=submit`）。
- **RSA 公钥获取**：`GET https://cas-paas.hzau.edu.cn/cas/jwt/publicKey`（返回 X.509 PEM 公钥）。
- **密码加密**：使用 `RSA/ECB/PKCS1Padding` 对 UTF-8 密码加密并做 Base64 编码，在**前端拼接 `__RSA__` 前缀**：`__RSA__<Base64(cipher)>`。
- **提交登录**：`POST https://cas-paas.hzau.edu.cn/cas/login?service=<urlencoded_target>`（`application/x-www-form-urlencoded`），成功后返回 `302` 并附带 `?ticket=ST-...` 跳转回目标系统完成各站点的 Cookie / Token 建立。

### 1.2 信息门户聚合只读接口（`portal-service.hzau.edu.cn` / `authx-service.hzau.edu.cn`）
- **应用目录全量查询**：`POST https://portal-service.hzau.edu.cn/v2/service/serviceShowAll?keyWord=&showPublic=false&returnType=label&showType=8aaa85387a3c9408017a3cd911c30037&my=false&serviceType=1,2,3,4`
- **首页个人常用服务**：`GET https://portal-service.hzau.edu.cn/portalCenter/v2/personalData/getServiceList`
- **当前用户信息**：`GET https://authx-service.hzau.edu.cn/personal/api/v1/personal/me/user`
- **校园卡余额**：`GET https://portal-service.hzau.edu.cn/v2/personalData/getMyECard`
- **水电费余额**：`GET https://portal-service.hzau.edu.cn/portalCenter/v2/personalData/getWaterElectric`
- **图书借阅概要**：`GET https://portal-service.hzau.edu.cn/v2/personalData/getMyBooks`
- **待办事务数**：`GET https://formflow.hzau.edu.cn/ttc/v1/count/ttcCount`
- **教学周与个人日程**：
  - `GET https://portal-service.hzau.edu.cn/v1/calendar/share/schedule/getWeekOfTeaching?today=YYYY-MM-DD`
  - `GET https://portal-service.hzau.edu.cn/v1/calendar/share/schedule/getEvents?startDate=YYYY-MM-DD&endDate=YYYY-MM-DD&reqType=DateView`

---

## 2. 公开免登录实时服务（校巴、充电桩）

### 2.1 智慧校巴（`car.hzau.edu.cn`）
- **Web 入口**：`https://car.hzau.edu.cn/passenger/pages/map`
- **全部线路与站点**：`GET https://car.hzau.edu.cn/api/routeStation/getAllStation`
  - 返回 `code: 200`、`data`: 线路数组（含 `routeId`, `routeCode`, `routeName`, `routeStationVOS` 站点列表等）。
- **在线校巴实时位置**：`POST https://car.hzau.edu.cn/api/base/homeMap/statOnlineVehicles`（Body: `{}`）
  - 返回 `data`: 含 `onlineCarCount` 及 `positions`（车辆号牌 `vi`、经纬度 `lng`/`lat`、时间 `tm`、车速 `speed` 等）。
- **校园地标**：`GET https://car.hzau.edu.cn/api/base/scenery/all?status=0`
- **最近站点查询**：`POST https://car.hzau.edu.cn/api/base/station/getRecentlyStation`

### 2.2 充电桩查询（`bus.hzau.edu.cn/cdz`）
- **Web 入口**：`https://bus.hzau.edu.cn/cdz/`
- **实时设备与插孔状态**：`GET https://bus.hzau.edu.cn/cdz/api/status`
  - 返回 `devices`（全校设备列表，含 `id`, `name`, `group` 如 `博园8栋`, `count` 总孔数, `free` 空闲孔数, `ports` 各插孔 `number`/`status`/`since` 等）、`server_time`、`interval`。
- **校园点位坐标**：`GET https://bus.hzau.edu.cn/cdz/map-places.json?v=2`
- **智能推荐**：`GET https://bus.hzau.edu.cn/cdz/api/advisor/params`、`GET https://bus.hzau.edu.cn/cdz/api/advisor?origin=&minutes=0`

---

## 3. 健康云（体测分数 / 体测预约 / 环湖跑）

- **门户位置**：`生活服务 -> 健康云`
- **系统地址**：`https://tygl.hzau.edu.cn/main.php`（CAS SSO 登录，PHP Session Cookie 鉴权，服务端渲染 HTML）
- **子菜单与数据页**：
  - **体质测试成绩**：`GET https://tygl.hzau.edu.cn/main.php?module=stu&title=stu_ht_score`（可选学年参数 `&year=2025-2026_1`）
  - **体测预约**：`GET https://tygl.hzau.edu.cn/main.php?module=stu&title=stu_ht_order`
  - **体育课成绩**：`GET https://tygl.hzau.edu.cn/main.php?module=stu&title=stu_pe_score`
  - **课外锻炼（环湖跑）**：`GET https://tygl.hzau.edu.cn/main.php?module=stu&title=stu_sun_score`（另有免跑申请 `stu_sun_special`、里程申诉 `stu_sun_addapply`）
  - **在线选课/考试/竞赛**：`stu_choose`、`stu_exam`、`stu_race_signup`、`stu_race_join`

---

## 4. 请假接口（新学工系统 & 本科请假流程）

### 4.1 新学工系统（推荐，JSON API 清晰）
- **系统入口**：`https://bkxgxt.hzau.edu.cn/`（CAS SSO + Cookie 鉴权）
- **下级菜单路径**：`服务大厅 (/service/fwdt) -> 日常事务`（包含 `请假申请`、`请假申请结果`、`销假申请管理`、`销假申请结果`、`返校打卡`、`离校趋向登记` 等）
- **核心接口**：
  - 全部服务目录：`GET https://bkxgxt.hzau.edu.cn/zftal-xgxt-web/fwgl/client/myAllFwList.zf`
  - 服务办理详情：`GET https://bkxgxt.hzau.edu.cn/zftal-xgxt-web/fwgl/client/details.zf?id=<serviceId>`
  - 我的申请记录（在办/退回/待审）：`GET https://bkxgxt.hzau.edu.cn/zftal-xgxt-web/bizFlow/applylist.zf?showCount=10&currentPage=1&flowStatus=underway%2Cback%2Cwait`
  - 学生基础信息：`GET https://bkxgxt.hzau.edu.cn/zftal-xgxt-web/teacher/xshx/commonXsxx.zf`

### 4.2 本科请假申请（BPM 流程平台）
- **门户入口**：`新生入学 -> 本科请假申请`
- **跳转地址**：`http://newlcpt.hzau.edu.cn/portal/r/w?sid=<sid>&cmd=CLIENT_BPM_WORKLIST_MAIN&processGroupId=obj_304e859e8e9d4893b8cd8751a402d767`

---

## 5. 网费、电费、学费与一卡通

### 5.1 网费（网络自助服务）
- **系统入口**：`https://zizhu.hzau.edu.cn/sso/ids`（CAS SSO + Cookie 鉴权，SSR HTML）
- **核心页面**：
  - 账户概况（余额、套餐、流量、在线设备）：`GET https://zizhu.hzau.edu.cn/home`
  - 用户信息：`GET https://zizhu.hzau.edu.cn/users`
  - 充值套餐页：`GET https://zizhu.hzau.edu.cn/pays`（跳转 `/pay/alipay`）
  - 故障报修：`GET https://zizhu.hzau.edu.cn/faults`

### 5.2 电费（学生购电 / 宿舍水电管理）
- **门户快速余额**：`GET https://portal-service.hzau.edu.cn/portalCenter/v2/personalData/getWaterElectric`
- **移动端主入口**：`https://sdgl.hzau.edu.cn/mobile/`（Bearer Token / Cookie 鉴权）
- **核心 JSON 接口**：
  - 房间与电费余额：`GET https://sdgl.hzau.edu.cn/api/base/roomUser/selectRoomListByUserId?userId=<userId>`
  - 用电趋势：`GET https://sdgl.hzau.edu.cn/api/home/queryEleTrendByTimeType?timeType=0`
  - 时段用电汇总：`GET https://sdgl.hzau.edu.cn/api/base/record/querySumUsageByTime?startTimeStr=YYYYMMDD&endTimeStr=YYYYMMDD&buildId=<roomId>`
  - 余额告警：`GET https://sdgl.hzau.edu.cn/api/home/queryWarnDetail?userId=<userId>&warnType=0&top=3`
  - 水表/用水信息：`GET https://sdgl.hzau.edu.cn/api/water/meter/getRoomWaterMeter?roomId=<roomId>`、`GET https://sdgl.hzau.edu.cn/api/water/order/getWaterUserInfo`

### 5.3 学费与财务（财务办公系统 / 校园统一支付平台）
- **财务办公系统**：`https://cwsppt.hzau.edu.cn/dlpt/caslogin.aspx` -> `Newindex.aspx`（提供 `jump.aspx?sysid=zfpt/zhcx/wsyy/...` 子系统入口）
- **统一支付平台**：`http://jccpay.hzau.edu.cn/`（经 `cwsppt` 单点跳转或使用账号+图形验证码登录，用于学费缴费与历史缴费查询）

### 5.4 一卡通
- **门户汇总余额**：`GET https://portal-service.hzau.edu.cn/v2/personalData/getMyECard`
- **网上服务大厅**：`https://ecard.hzau.edu.cn/`（需学工号+查询密码+图形验证码登录，用于流水与挂失）

### 5.5 缴费入口与支付跳转可行性（2026-12-06 验证）

| 费用 | 官方入口 | 支付渠道 | 验证结论 |
| --- | --- | --- | --- |
| 学费 | `http://jccpay.hzau.edu.cn/` | 支付宝 / 微信（以收银台为准） | 登录页含 `txt_yhm`、`txt_pwd`、`txt_yzm` 与 `__VIEWSTATE`，图形验证码阻断纯自动登录；财务平台 CAS SSO 可进入 `Newindex.aspx`，但 `jump.aspx?sysid=zfpt/zhcx` 均返回“用户信息丢失” |
| 网费 | `https://zizhu.hzau.edu.cn/pays` | 支付宝直链、企业微信 | 已用真实账号验证：CAS 登录后 `/pays` 返回 `302 -> /pay/alipay`；`/pay/wechat`、`/pay/wxpay` 为 `404`；微信渠道走“企业微信 > 工作台 > 缴费 > 网络缴费” |
| 电费 | `https://sdgl.hzau.edu.cn/mobile/` | 企业微信（微信支付） | 电控移动端为企业微信 OAuth + Token 鉴权，充值页 `pages/topUpPayment/CN/index`，支付接口 `GET /api/wx/pay`，未发现支付宝入口；账号登录接口为 `POST /login`（含验证码） |

企业微信 OAuth 入口（`sdgl` 前端常量）：

```text
https://open.weixin.qq.com/connect/oauth2/authorize?appid=wxc0d5e05946cff6e1
&redirect_uri=https%3A%2F%2Fsdgl.hzau.edu.cn%2Fmobile%2Fpages%2Fpreposition
&response_type=code&scope=snsapi_base&agentid=1000143&state=qywx#wechat_redirect
```

**实现边界**：客户端 `CampusPaymentService` 仅返回官方缴费入口与渠道跳转链接；网费登录后只读取 `/pays` 的 302 Location，不跟随进入支付收银台；不提交订单、不代扣款、不保存支付凭据。真实支付需用户在官方页面或企业微信内手动确认。学费因图形验证码与财务子系统“用户信息丢失”无法端到端实测；电费因企业微信 OAuth/账号验证码无法在纯脚本环境完成实付验证。

---

## 6. 运动场地预约（智慧场馆 `zhcg.hzau.edu.cn`）

- **入口 URL**：`https://zhcg.hzau.edu.cn/#/home`
- **接口前缀**：`/site`
- **请求鉴权与签名规范**：
  - Header：`token: <登录Token>`（或 `guestToken`）、`Language-Set: zh_CN`
  - Query 签名参数：`appId=1497016617475903488`、`timeStamp=<毫秒时间戳>`、`nonce=<32位随机串>`、`sign=md5("appId=1497016617475903488&nonce=" + nonce + "&timeStamp=" + timeStamp + "&key=" + key)`（其中 32 位 `key` 由前端常量算法生成）
- **核心接口清单**：
  - 场馆类型与场景列表：`GET /site/api/site/siteType`、`GET /site/api/site/scene/list`、`GET /site/api/site/scene/detail`
  - 当日/跨日可预约场地与时段：`POST /site/api/reserve/current/page`、`POST /site/api/reserve/current/detail`、`POST /site/api/reserve/current/period`、`POST /site/api/reserve/quick/current`
  - 个人预约记录与配额：`GET/POST /site/api/reserve/reserveRecord`、`.../historyRecord`、`.../record/quota`
  - 预约提交与取消（写操作）：`POST /site/api/reserve/lockSite`、`POST /site/api/reserve/addReserve`、`POST /site/api/reserve/cancelReserve`

---

## 7. 数智后勤其他常用服务（`bus.hzau.edu.cn`）

- **校园维修**：`https://bx.hzau.edu.cn/wxweb/`
  - 我的报修单：`POST https://bx.hzau.edu.cn/appor/wx/repair/list?t=<ts>&applicantId=<xh>&queryMyRepair=1&page=1&size=10`
  - 用户与角色：`GET https://bx.hzau.edu.cn/appsys/sys/user/info`
  - 校区/楼栋/项目字典：`POST https://bx.hzau.edu.cn/appor/baseset/campus/getCampus?t=<ts>&type=houqin`、`.../building/getBuilding`、`.../maintenanceItemGroup/getMaintenanceItemGroup`
- **公寓服务**：`https://gyxc.hzau.edu.cn/homedl/sso-client/index` -> `POST https://gyxc.hzau.edu.cn/kiosk-home/get_config`、`POST https://gyxc.hzau.edu.cn/kiosk-home/get_user`
- **西苑速购（云仓商城）**：`https://shop.hzau.edu.cn/`（公开 API：`GET /api/pc/get_category_product`、`GET /api/seckill/list/283`）
- **实验物资**：`https://sywz.hzau.edu.cn/m`
- **智慧食安**：`https://zhsa.hzau.edu.cn/Easy7/#/`

---

## 8. 本研教学一体化平台（正方教务 `byjxyt.hzau.edu.cn`）

- **入口 URL**：`http://byjxyt.hzau.edu.cn/xtgl/index_initMenu.html?jsdm=xs`（CAS SSO + Cookie 鉴权）
- **常用菜单与接口**：
  - 学生课表：`POST http://byjxyt.hzau.edu.cn/kbcx/xskbcx_cxXsKb.html?gnmkdm=N2151`
  - 考试信息：`http://byjxyt.hzau.edu.cn/kwgl/kscx_cxXsksxxIndex.html?gnmkdm=N358105`
  - 空闲教室：`http://byjxyt.hzau.edu.cn/cdjy/cdjy_cxKxcdlb.html?gnmkdm=N2155`
  - 校历查询：`http://byjxyt.hzau.edu.cn/pkgl/xlglMobile_cxXlIndexForxs.html?gnmkdm=Y210501`
