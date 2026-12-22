# AI Development Agency

> 面向企业软件研发的 AI 虚拟研发团队规范库。  
> 当前版本：**v2.12.1**

AI Development Agency 不自建模型运行时或独立编排服务，而是把研发岗位、技术规则、工作流程和项目背景整理成结构化规范，供 **Cursor、Codex、Reasonix、DeepSeek Harness** 等 AI Coding 工具共同使用。Cursor 项目可额外安装原生 Subagents 配置，由 Cursor Runtime 执行并行任务；其他工具继续按各自能力运行。

## 1. 核心理念

把软件研发拆成九个核心维度：

| 层次      | 解决的问题     | 目录                  |
| --------- | -------------- | --------------------- |
| Agent     | 谁来做         | `agents/`             |
| Rule      | 怎么做         | `rules/`              |
| Workflow  | 按什么顺序做   | `workflows/`          |
| Context   | 在什么背景下做 | `context/`            |
| Policy    | Agent 能做什么、哪些能力被运行时限制 | `policies/` + `.cursor/agents/` |
| Evaluation | 路由与权限配置是否符合预期 | `evaluations/` + `scripts/evaluate.sh` |
| Evidence  | 任务结果、验证、Review 与人工介入数据 | 项目 `.ai/evidence/` |
| Evolution | 规范如何基于反馈演进 | `evolution/` + `rules/evolution.md` |
| Skill     | 轻量场景即调即走 | `skills/`            |


可选扩展：Profile（`profiles/`）保存个人偏好，只有用户主动加载后生效，不属于团队强制规则。

核心关系：

```text
任务（直接下，不必先跑命令）
 ↓
规范路由（AGENTS.md / Cursor 规则 / agency-route 技能）
 ↓
注入命中规则的摘要
 ↓
读取真实项目代码
 ↓
实现
 ↓
测试 / Review
 ↓
汇报结果（含规则反馈）
```

所以本仓库不是简单的 Prompt 集合，而是一套可复用的 AI 研发角色与研发流程规范。

## 沟通规则与个人偏好

- `rules/communication.md`：常驻表达规则，先结论、少废话、语言清楚；定义类简单问题默认 1—3 句话，再按任务复杂度展开。
- `profiles/default.md`：可选的个人沟通偏好，只在用户主动配置或加载后生效。
- 各工具的全局配置机制不同，接入边界见 `adapters/global-preferences.md`。仓库文件不会自动改变 ChatGPT 等独立会话的行为。

## UI/UX 交互体验与视觉工程标准

`rules/ui-ux-design.md` 将交互精度、响应速度、状态连续性、信息架构、视觉工艺、人体工学、无障碍、AI 交互和容错伦理整理为可路由的专项标准。页面设计、交互优化和体验评审任务会自动命中；不会要求每个页面机械实现全部设计模式。`skills/ui-ux-review/` 提供基于真实页面和可复现证据的审查流程。

## Cursor 原生多 Agent（v2.9.0）

Cursor 项目接入 Agency 后，可通过项目根目录 `.cursor/agents/` 自动发现后端实现、前端实现、QA 和只读代码审查 Agent。主 Agent 根据任务复杂度决定是否委派，默认最多并行 3 个子 Agent；任务简单时不并行。**默认共享当前项目工作区，按文件所有权隔离写入范围；Worktree 仅作需用户确认的例外，不会因并行自动创建。**新项目首次执行 `agency init <项目目录>`；中央仓库拉取更新后，可执行 `agency sync <项目目录>` 只补充缺失的 Skill / Cursor Agent，并刷新 Agency 管理的路由区块，不覆盖已有资源。用户自建同名 Agent 不会被覆盖。DSH 仍是独立备用工具，不会因这项配置自动成为 Cursor 子 Agent。详见 [Cursor 多 Agent 协作规范](docs/cursor-multi-agent.md)。

## Agent 权限、Evaluation 与任务证据（v2.11.0）

- Cursor 项目级自定义子 Agent 中，`code-reviewer` / `qa-reviewer` 声明 `readonly: true`，由 Cursor Runtime 限制文件修改和状态变更类 Shell 操作；前后端实现 Agent 显式 `readonly: false`。策略清单见 `policies/agent-capabilities.tsv`，`agency validate` 会检查配置是否漂移。
- 默认共享当前项目工作区，由主 Agent 分配不重叠的文件所有权；只读任务可并行，写入范围重叠或接口契约未定时串行。提示词里的文件范围只是协作约定，不等于操作系统权限隔离。Worktree 只用于确有隔离需要的例外场景，创建前必须向用户说明并获得确认。Cursor 的运行模式、Read Access 和沙箱设置仍需由使用者在本机配置。
- `agency evaluate --strict` 运行确定性路由用例；`agency validate` 另外检查 Agent 权限声明，并把两者和 Evidence 自测纳入 CI。它们评估的是 Agency 控制面配置，不是 LLM 生成代码质量的完整基准。
- `agency evidence record ...` 将真实任务结果与验证指标追加保存到项目 `.ai/evidence/tasks/`；`agency evidence report` 汇总成功率、验证通过率、Review 覆盖率、多 Agent 使用率、人工介入、耗时和已知成本。当前数据是显式人工自报，不是 Cursor / DSH Token 或账单遥测。
- 不记录原始 Prompt、完整模型输出、密钥或患者 / 客户敏感信息。耗时和成本未知时保持未知，不得填 0 冒充实际测量。

详见 [Cursor 多 Agent 权限说明](docs/cursor-multi-agent.md) 与 [Evaluation / Evidence 指南](docs/evaluation-and-evidence.md)。

## 工程能力规则（v2.8.0）

本版本新增六个按任务条件加载的工程能力域：

| 规则 | 主要覆盖 | 典型触发场景 |
| --- | --- | --- |
| `rules/architecture.md` | 模块边界、依赖方向、DDD、架构取舍 | 架构设计、重构、跨模块调整 |
| `rules/api.md` | API 契约、幂等、错误码、分页、版本演进 | 新增接口、前后端联调、Webhook |
| `rules/caching-concurrency.md` | 缓存一致性、分布式锁、限流、背压 | 热点缓存、高并发、队列积压 |
| `rules/reliability.md` | 超时、重试、熔断、降级、恢复 | 外部依赖、异步任务、生产故障 |
| `rules/testing.md` | 单元 / 集成 / E2E、契约、Fuzz、压力测试 | 开发、Bug 修复、发布验收 |
| `rules/observability.md` | 日志、指标、追踪、审计、SLO | 排障、上线、监控和告警 |

`docs/engineering-patterns.md` 是按需查阅的设计模式参考，不作为常驻强制规则。SQL Server 事务、并发控制与版本化迁移补充在 `rules/sqlserver.md`。

这些内容不会在每个任务中全部加载，由 `routes/table.tsv` 按任务关键词选择规则、Agent 和工作流；架构模式及技术策略必须结合真实场景，不机械套用。

## 2. 重要边界

Agency 不自建 Multi-Agent Runtime；实际并行执行由具体 Coding 工具的原生 Agent Runtime 提供。Cursor 通过项目根目录 `.cursor/agents/*.md` 安装精简子 Agent，`agency init` 会自动完成安装。主 Agent 根据任务复杂度自动决定是否委派，简单任务仍由主 Agent 独立完成。

读取角色 Markdown 本身不等于启动独立 Agent；不支持子 Agent 的工具继续按单 Agent + Workflow 执行。Agency 不绑定 Orca、外部编排器或特定模型供应商。详见 `docs/cursor-multi-agent.md`。

## 3. 仓库结构

```text
AI-Development-Agency/
│
├── AGENTS.md                 # 总控规则 / AI 入口
├── .cursor/agents/           # Cursor 原生子 Agent 适配（由 agency init 安装到业务项目）
├── agents/                   # AI 研发岗位
│   ├── ai/                   # AI / Prompt / RAG / Multi-Agent
│   ├── backend/              # Java / Python / API
│   ├── database/             # SQL Server / SQL Review
│   ├── design/               # UI / UX / Design Review
│   ├── frontend/             # Vue / React / 前端 Review
│   ├── healthcare/           # 医疗 / DRG-DIP / 医保审核
│   ├── leadership/           # Tech Lead / 架构 / 项目理解
│   ├── product/              # 产品 / 需求 / 项目管理
│   └── quality/              # QA / 测试 / Review / Security
│
├── rules/                    # 通用技术与研发规则（架构 / API / 并发 / 可靠性 / 测试 / 可观测性）
├── workflows/                # 常见研发流程
├── context/                  # 项目与技术背景
├── adapters/                 # Codex / Reasonix / DeepSeek Harness
├── contracts/                # Agent / Workflow 输出约定
├── artifacts/                # 标准研发产物
├── validation/               # 验证与质量检查（scripts/validate.sh 门禁）
├── evolution/                # 规则自进化（feedback / proposals / archive / metrics）
├── routes/                   # 任务/文件 → 规范 的单一路由表
├── checks/                   # 增量门禁规则表（catalog.tsv）
├── policies/                 # Agent 能力与运行时权限声明
├── evaluations/              # 确定性路由评估用例
├── skills/                   # 场景技能层（agency-route / agency-check / ui-ux-review / git-commit）
├── profiles/                 # 可选个人偏好配置（不作为团队强制规则）
├── scripts/                  # 工具链：agency CLI + 初始化 / 校验 / 进化脚本
├── templates/                # 项目 AGENTS.md / hook / CI / 提案等模板
├── docs/                     # 使用手册、Cursor 多 Agent、设计模式参考、规则清单、批量初始化、团队推广方案
├── CHANGELOG.md              # 规则版本变更记录
└── .github/                  # CI（validate.yml 规范守门）
```

## 4. 快速开始（30 秒）

```bash
# 1) macOS / Linux：安装 agency 命令到 PATH（~/.local/bin 或 ~/bin）
#    Windows 见下方「4.2 在 Windows 上安装」
./scripts/install-cli.sh

# 2) 接入你的项目：.ai/agency 软链 + 项目 AGENTS.md + 路由段 + 全部技能
#    之后直接对 AI 下任务即可，不必先记 agency use / agency route
agency init ~/workspace/你的项目

# 2b) 中央 Agency 后续有新增资源时，只补充新内容（不会重装已有 Skill / Agent）
agency sync ~/workspace/你的项目

# 2c) 想一步装全（连增量门禁一起）：加 --with-gate
agency init ~/workspace/你的项目 --with-gate

# 3) 可选：检查这次任务会命中哪些摘要
agency route --task "给审核加一个查询接口" --files Foo.java

`agency init` 还会自动初始化项目本地记忆 `.ai/memory/` 并安装 `agency-memory` 技能。后续 Agent 在任务开始时读取历史记忆，收尾时自动判断是否需要保存；用户不必每次手动运行记忆命令。Cursor 另有会话启动/结束 Hook。

# 4) 若第 2 步没加 --with-gate，单独补装门禁（git hook + CI + Cursor stop hook）
agency check --install ~/workspace/你的项目

# 5) 随时自查接入状态：AGENTS.md / 技能 / 门禁 / hook 哪项缺一目了然
agency status ~/workspace/你的项目

# 6) 规则反馈由 Agent 在任务收尾时自动检查并记录；需要时可手动查看汇总
agency evolve
```

> 完整日常用法见 `docs/日常使用手册.md`（含「怎么知道规范有没有被用到」和「门禁怎么做」）；校验规范库用 `agency validate`。
> 当前有哪些硬规则、想删哪些，见 `docs/规则清单.md`。增量门禁见 `agency check` / `contracts/check-contract.md`。

## 4.1 项目级跨会话记忆

每个项目拥有独立的 `.ai/memory/`，多个支持项目指令与 Skills 的 Coding Agent 共享同一份 Markdown 记忆。它记录项目决策、架构边界、确认约束、关键事实、已验证修复和任务交接。

- 会话开始：Agent 读取 `WORKSPACE_MEMORY.md`，并按当前任务打开相关记录。
- 任务结束：Agent 自动提炼本轮真正有复用价值的知识；有新内容时内部调用记忆 CLI 保存，无新内容不写空记录。
- Cursor：执行过 `agency check --install` 后，`sessionStart` 尝试注入摘要，`stop` Hook 在研发任务结束时兜底检查记忆回执；Hook 仅作加速和提醒，项目规则仍要求 Agent 主动读取。
- Codex / DeepSeek Harness 等：通过项目 `AGENTS.md` 与 `.agents/skills/agency-memory/` 使用同一套流程；不假设所有工具均有相同生命周期 Hook。
- 隐私：记忆默认仅保存在本机并由 `.ai/memory/.gitignore` 排除，不上传原始对话、不提交 Git。禁止保存密钥、令牌和患者/客户敏感信息。

相关设计、命令、状态定义与边界见 [docs/project-memory.md](docs/project-memory.md)。

## 4.2 在 Windows 上安装

Windows 与 macOS、Linux 使用同一套命令。业务命令仍在 `scripts/agency.sh`，不另写一套。PowerShell 和 CMD 通过 `agency.cmd` 调用 Git for Windows 自带的 Bash。

前提：安装 [Git for Windows](https://git-scm.com/download/win)，并保留 Git Bash。选择「仅当前用户」时不需要管理员。不要把 `C:\Windows\System32\bash.exe`（WSL 入口）当作 Git Bash。

在 PowerShell 5.1 或 PowerShell 7 中，进入本仓库后执行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install-cli.ps1
```

安装器会：

- 把启动器写到 `%LOCALAPPDATA%\Programs\AI-Development-Agency\bin\agency.cmd`
- 只把这个目录加入**当前用户** PATH；已存在则不重复添加
- 不修改系统 PATH，不要求管理员

然后**关闭并重新打开** PowerShell 或 CMD，执行：

```text
agency version
agency help
agency init C:\work\你的项目
agency memory status C:\work\你的项目
agency validate
```

`agency help`、`agency version`、`agency init`、`agency memory`、`agency validate` 以及其余现有子命令都经过同一个启动器。参数、退出码、带空格的路径和中文路径会原样交给 `scripts/agency.sh`。

自定义目录：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\install-cli.ps1 -BinDir "D:\tools\agency bin"
```

在 Git Bash 里执行 `./scripts/install-cli.sh` 时，脚本会识别 Windows，并改走上面的 PowerShell 安装器。只在 Git Bash 里创建的符号链接不能给 PowerShell 和 CMD 用。需要给安装器指定目录时：

```bash
AGENCY_BIN="/d/tools/agency bin" ./scripts/install-cli.sh
```

Git 已安装但 `bash.exe` 不在默认路径时，设置当前用户环境变量 `AGENCY_BASH` 为 `bash.exe` 的完整路径，例如 `C:\Program Files\Git\bin\bash.exe`，然后重新打开终端。找不到 Git Bash 时，`agency` 和安装器都会给出下载地址和这条设置方法，并且不会改 PATH。

`git pull` 更新仓库后，已安装的 `agency` 会直接运行仓库里的新 `scripts/agency.sh`，一般不用重装。仓库换了位置，或 `agency.cmd` 本身有变，再执行一次 `install-cli.ps1`。重复执行是安全的。

## 5. 当前覆盖的角色

### 产品

- Product Manager
- Requirements Analyst
- Project Manager

### UI / UX

- UI Designer
- UX Designer
- Design Reviewer

### 前端

- Vue Developer
- React Developer
- Frontend Reviewer

### 后端

- Java Architect
- Java Developer
- Python Developer
- API Designer

### AI

- AI Engineer
- Prompt Engineer
- RAG Engineer
- Multi-Agent Architect

### 数据库

- SQL Developer（通用 SQL）
- SQL Server DBA
- SQL Server Performance
- SQL Reviewer

### 医疗

- Healthcare Domain Expert
- DRG/DIP Expert
- Medical Insurance Reviewer

### 质量 / 架构

- QA Engineer
- API Tester
- Code Reviewer
- Security Reviewer
- AI Tech Lead
- Software Architect
- Codebase Onboarding
- Agency Curator（规范自进化评审）

完整角色以 `agents/` 目录实际文件为准。

## 6. 当前支持的 AI Coding 工具

通过 `adapters/` 提供接入说明，目前包括：

- **Cursor**
- **Codex**
- **Reasonix**
- **DeepSeek Harness**

统一关系：

```text
                 AI Development Agency
                           │
     ┌──────────┬──────────┼──────────┬──────────┐
     ↓          ↓          ↓          ↓          ↓
  Cursor     Codex     Reasonix  DeepSeek    其它读
     │          │          │      Harness   AGENTS.md
     └──────────┴──────────┴──────────┴──────────┘
                           ↓
                  同一张 routes/table.tsv
```

**工具是运行层，Agency 是规范层。**

不要为了适配某一个工具，把完整 Agent Prompt 复制到工具自己的配置目录中。

## 7. 如何接入真实项目

推荐采用：

> **中央 Agency + 项目级 `AGENTS.md` + `.ai/agency` 稳定入口**

例如：

```text
~/workspace/
│
├── AI-Development-Agency/
│
├── project-a/
│   ├── AGENTS.md
│   └── .ai/
│       └── agency -> ../../AI-Development-Agency
│
├── project-b/
│   ├── AGENTS.md
│   └── .ai/
│       └── agency -> ../../AI-Development-Agency
│
└── project-c/
    ├── AGENTS.md
    └── .ai/
        └── agency -> ../../AI-Development-Agency
```

项目统一通过：

```text
.ai/agency/
```

访问中央 Agency。

**不要在项目 `AGENTS.md` 中写死中央仓库的绝对路径。**

这样移动整个 workspace、换目录或者换电脑时，不需要重新修改大量路径。

## 8. 项目级 AGENTS.md 的职责

中央 Agency 负责通用规范，项目自己的 `AGENTS.md` 负责项目特有信息：

```text
项目 AGENTS.md
│
├── 项目是什么
├── 当前技术栈
├── 项目特殊规则
├── 构建 / 测试命令
├── 数据库说明
└── .ai/agency 入口
```

不要把中央 Agency 的所有规则复制进每个项目。

推荐关系：

```text
中央 Agency
    ↓
通用 Agent / Rule / Workflow
    ↓
项目 AGENTS.md
    ↓
真实项目代码
```

## 9. 一个典型任务

例如：

> 给现有 Java 医保审核系统增加一个规则查询接口。

用户**直接说这句话**。不要先输入 `agency use`。

工具自动：读项目 `AGENTS.md` 路由段 → 命中 Java + 医保摘要 → 再读代码 → 实现。

若要人工核对命中了什么：

```bash
agency route --task "给现有 Java 医保审核系统增加一个规则查询接口" --files Foo.java
```

对于简单任务，不需要强行加载所有 Agent。

核心原则：

> **选择最小必要 Agent，而不是 Agent 越多越好。**

## 10. 风险等级

### L1 — 低风险

- 单文件修改
- 小范围 Bug 修复
- 不改变公共 API
- 不改变数据库 Schema

使用对应 Agent + Rule + 最小验证即可。

### L2 — 中风险

- 跨模块开发
- 前后端联动
- 多技术层修改
- 较大范围重构

需要 Workflow，并至少进行一次 QA 或 Code Review。

### L3 — 高风险

- 数据库迁移
- 核心医保规则
- 权限系统
- 敏感医疗数据
- 大批量数据处理
- 核心 AI 决策
- 核心架构调整

根据实际情况增加：

- Architecture Review
- QA
- Security Review
- Code Review
- Rollback 方案
- 验证证据

## 11. 全局研发原则

与总控 `AGENTS.md` §6 一致（常驻红线）。语言/领域细则走规范路由。

1. 先理解现有系统再修改；不凭空假设已有结构。
2. 保持最小变更面；禁止无关重构；不擅自替换技术栈。
3. 不删除或覆盖未知用途的代码、配置、数据。
4. 密钥不进源码、不进日志；外部输入不可信；SQL 必须参数化；API 必须认证、授权和输入校验。
5. 关键逻辑必须有可验证路径；数据与日志最小必要。
6. 有意简化必须 `agency: <上限>, <升级路径>` 留痕。
7. 完成后说明改了什么、为什么、怎么验证、还有什么风险。
8. 规范库自身的任务必须记规则反馈；业务仓库建议记录，不强制每次。

## 12. 三种工具怎么分工

### Codex

更适合：

- 日常编码
- Bug 修复
- 重构
- 测试
- Code Review
- 多文件代码修改

进入具体项目后，让 Codex 读取项目 `AGENTS.md`，再按任务加载 Agency 中的 Agent / Rule / Workflow。

### Reasonix

更适合：

- 复杂任务分析
- 任务拆解
- Subagent 协作
- 复杂代码理解
- Review

可以把 Agency 中的 Agent 定义作为 Reasonix 的角色 / Profile / 上下文来源。

### DeepSeek Harness

更适合：

- 使用 DeepSeek 模型进行研发任务
- 自定义 Harness / Tool / Context
- 将 Agency 作为上层研发规范

具体接入方式：

```text
adapters/deepseek-harness.md
```

## 13. 当前阶段暂时不做什么

为了避免过早复杂化，当前阶段暂时不做：

- 不新增大量 Agent
- 不把 Agency 改造成完整 Multi-Agent Runtime
- 不绑定某一个 AI Coding 工具
- 不复制 Agent Prompt 到多个工具目录
- 不引入复杂中心化调度服务
- 不为了“看起来像 Agent 平台”而增加不必要的代码

当前最重要的是：

> **先让 Agent / Rule / Workflow 真正进入日常研发，并验证它是否能够稳定提升开发质量。**

## 14. 推荐使用顺序

```text
第一阶段
项目 AGENTS.md
      ↓
AI Development Agency
      ↓
Codex / Reasonix / DeepSeek Harness

第二阶段
真实项目持续使用
      ↓
发现问题 → agency feedback 记录反馈
      ↓
agency propose 创建提案
      ↓
agency-curator 评审合并（evolution-review workflow）

第三阶段
积累稳定研发模式
      ↓
再考虑 Runtime / 自动编排
```

不要一开始就做复杂的 Agent 平台。

先把：

> **规范 → AI → 代码 → 验证**

这个闭环真正跑通。

## 15. 规则自进化（Evolution）

任务收尾时 Agent 自动自检并记录真实问题，最后一行给出 `agency-feedback: checked=yes recorded=<path|none>`。看不到这行就是没做。Cursor stop hook 在有改动或刚提交且缺少回执时会再追问一次。`agency evolve` 与每周 GitHub Actions 自动汇总，达到阈值时创建评审 Issue；Curator 核验证据、形成提案并通过 PR 交付，人工审核合并。闭环：

```text
任务 → 自动反馈 → 定时汇总/提醒 → Curator 核验与提案 → PR → 人工合并 → 版本化 → 再使用
```

- 治理规则：`rules/evolution.md`
- 评审角色：`agents/leadership/agency-curator.md`
- 评审流程：`workflows/evolution-review.md`
- 日常命令：`agency feedback`（Agent 自动调用）、`agency evolve`（自动汇总）、`agency review`（评审简报）
- 定时汇总：`.github/workflows/evolution-review.yml`，每周检查最近 30 天反馈，达阈值创建 GitHub Issue
- GitHub Actions 只负责统计与提醒；语义分析由 Curator 完成，规则修改通过 PR，默认不自动合并
- 详见 `docs/日常使用手册.md`

## 15.1 让技能在各智能体里真正生效

`skills/` 下的技能**放在本仓库里不会被任何工具自动发现** —— 各工具只扫自己的技能目录。
把技能软链到用户级中立目录，即可在 Cursor / Claude Code / Codex 中对所有项目生效：

```bash
mkdir -p ~/.agents/skills
for s in debt diff-review task-audit agency-task agency-feedback agency-route agency-check git-commit; do
  ln -sfn ~/workspace/AI-Development-Agency/skills/$s ~/.agents/skills/$s
done
```

- 软链而非复制：规范库更新后技能自动跟随，避免出现多份漂移。
- 生效需**新开一个会话**（工具在会话启动时扫描技能目录）。
- 技能必须带 frontmatter（`name` + `description`）才会被发现，详见 `skills/README.md`。

> 常驻红线规范不要做成技能（技能是按需触发，漏一次即失效），应进项目根目录
> `AGENTS.md`；真正的强制靠 `agency check`（git hooks + CI，只卡增量）。载体如何归属见
> `docs/载体归属迁移清单.md`，团队推广路径见 `docs/团队推广方案.md`。

## 16. 最终目标

```text
                 人
                 │
                 ↓
              提出需求
                 │
                 ↓
        ┌────────────────────┐
        │ AI Development     │
        │ Agency             │
        └────────────────────┘
                 │
       ┌─────────┼─────────┐
       ↓         ↓         ↓
     Agent      Rule    Workflow
       │         │         │
       └─────────┼─────────┘
                 ↓
        Codex / Reasonix /
        DeepSeek Harness
                 ↓
             真实项目代码
                 ↓
          Test / QA / Review
                 ↓
              可交付结果
```

**Agency 定义“应该怎样研发”，AI Coding 工具负责“真正去执行”。**

## 17. 仓库

GitHub：

https://github.com/yzz521/AI-Development-Agency

当前阶段优先保持架构稳定，基于真实研发场景持续验证，再决定是否增加新的 Agent、Workflow 或 Runtime 能力。
