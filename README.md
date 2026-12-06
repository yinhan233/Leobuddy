# Leobuddy

华中农业大学校园生活个人助手与标准化接口服务，旨在将教务查询、考试安排、课程表、南湖跑、寝室电量、空教室与图书馆等校园能力封装为模型无关的标准接口，供各类 AI 助手与自动化工作流统一调用。

## 目录结构

```text
Leobuddy/
├── .gitignore
├── README.md
├── src/
│   └── leobuddy/         # 核心客户端（零第三方依赖）
│       ├── __init__.py
│       ├── crypto.py     # RSA/ECB/PKCS1Padding 密码加密
│       └── client.py     # 登录、MFA、教务与校园生活接口客户端
├── scripts/
│   └── verify_api.py     # 小型接口验证实例脚本
├── tests/
│   └── test_crypto_and_client.py
└── reverse/
    ├── apk/              # [本地忽略] 原始安装包
    ├── apk-extracted/    # [本地忽略] 解包产物
    ├── jadx-out/         # [本地忽略] 反编译输出
    ├── tools/            # [本地忽略] 逆向辅助工具
    ├── wxapkg/           # [本地忽略] 小程序解包目录（预留）
    └── findings/         # 可提交的接口分析与设计文档
        ├── apk-api-spec.md
        └── agent-interface-design.md
```

## 快速验证

```powershell
# 运行本地单元测试
python -m unittest discover -s tests -v

# 仅验证校园网连通性与免登录公共接口
python scripts/verify_api.py --public-only

# 交互式验证登录及南湖跑/成绩/考试/课表等接口（支持自动适配终端输入）
python scripts/verify_api.py

# 若集成终端下隐藏输入仍有异常，可显式开启明文输入或复制 .env.example 为 .env
python scripts/verify_api.py --plain-input
```

## 分支与提交规范

- `main`：稳定主分支。
- `feat/<topic>`：功能开发分支；`接口`：校园接口调研与实现分支（当前分支：`接口`）。
- 严禁提交 `.apk`、解包/反编译目录、`.wxapkg`、`.env`、`secrets/`、`reverse/findings/private/` 等敏感或大体积产物。
