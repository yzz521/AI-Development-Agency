# Cursor 原生多 Agent 协作规范

## 目标

不引入 Orca 或独立编排服务，直接使用 Cursor 当前版本提供的 Subagents、Agents Window、Worktrees 能力。用户正常描述需求后，主 Agent 根据任务复杂度自动决定是否委派；简单任务不启动子 Agent。

## 组件与职责

- **主 Agent（Orchestrator）**：唯一任务负责人。负责理解需求、读取项目规范、风险分级、拆分任务、定义接口和文件所有权、协调依赖、整合 diff、执行最终验收。
- **backend-implementer**：可写后端分配范围；共享工作区中必须遵守主 Agent 划分的文件所有权。
- **frontend-implementer**：可写前端分配范围；共享工作区中必须遵守主 Agent 划分的文件所有权。
- **qa-reviewer**：Cursor Runtime 只读子 Agent，独立分析验收条件、设计测试和执行非变更型检查。
- **code-reviewer**：Cursor Runtime 只读子 Agent，基于实际 diff 进行代码与安全审查。

Cursor 子 Agent 定义位于项目根目录 `.cursor/agents/*.md`。子 Agent 的名称、能力与 `readonly` 设置以 `policies/agent-capabilities.tsv` 为核对清单。

## Runtime 权限策略

### 项目级子 Agent 权限

Cursor 项目自定义子 Agent 支持 `readonly` frontmatter：

| Agent | 配置 | 用途 |
| --- | --- | --- |
| `backend-implementer` | `readonly: false` | 在明确分配的后端范围内实现 |
| `frontend-implementer` | `readonly: false` | 在明确分配的前端范围内实现 |
| `qa-reviewer` | `readonly: true` | 禁止文件编辑和状态变更型 Shell 操作 |
| `code-reviewer` | `readonly: true` | 禁止文件编辑和状态变更型 Shell 操作 |

`readonly: true` 是 Cursor Runtime 的权限限制，不是只靠 Prompt 说“不要修改”。该限制针对子 Agent 的本地写入能力；Cursor 没有可在 frontmatter 中声明的任意逐工具 allowlist。不要将只读声明解释为对外部 MCP/API 所有副作用的万能隔离。权限清单由 `bash scripts/agent-policy-check.sh` 自动核对，并纳入 `agency validate`。

### Cursor 本机沙箱设置

子 Agent 的 `readonly` 与整个工作区访问边界是两件事。使用者还需要在 Cursor 本机设置：

1. 打开 **Cursor Settings → Agents → Execution and Approvals**（不同版本可能显示为 Approvals & Execution）。
2. **Read Access** 设为 **Workspace**，减少 Agent 读取项目目录外文件的机会。
3. **Run Mode** 选择带 Sandbox 的 Allowlist 模式；不要使用 **Run Everything**，不要批准要求解除沙箱后执行的命令。
4. 不需要的命令不要加入 allowlist；敏感文件和目录仍应配置在项目 `.cursorignore` 中。
5. 任何需要越过工作区或沙箱边界的操作，都应由用户单独判断，不可让 Agent 自行扩大权限。

注意：Read Access = Workspace 只对适用的沙箱执行路径生效；关闭沙箱、使用 Run Everything 或批准越权执行会削弱该边界。仓库中的 Markdown 无法替使用者设置或锁定 GUI 权限，因此本策略由“项目级只读 Agent 配置 + 本机运行模式 + 人工审批纪律”共同构成，而不是宣称单一配置可以防止所有越权。

### 并行写入的工作区隔离

- `readonly: false` 的实现 Agent 仍然能写入其运行工作区。
- Prompt 中的文件所有权列表只用于协作分工，不构成文件系统硬隔离。
- 默认共享当前项目工作区，主 Agent 必须在写入前为每个实现 Agent 划分不重叠的文件所有权；不同 Agent 不得同时修改同一文件或未定的共享契约。
- 只读调研、测试设计和审查可并行；写入范围重叠、共享配置或接口未定时必须串行，或由主 Agent 统一修改。
- 子 Agent 不得覆盖其他 Agent 的进行中修改，不得清理或重置用户已有改动。主 Agent 负责检查 `git status`、完整 diff、整合结果并重新运行测试。
- Worktree 仅用于必须比较同一模块不同实现，或无法通过文件所有权安全并行的例外情况；创建前必须向用户说明原因、准确路径、分支、整合与清理计划并获得确认。
- 所有子 Agent 均不得自行提交、推送或合并。

### 其他 Runtime 的边界

DSH、Codex 或其他工具不会自动继承 Cursor 的 `readonly` 配置。未为具体 Runtime 建立并测试独立权限适配器前，其他工具的“只读”仅属于工作流程约束，不能宣称有同等运行时强制隔离。

## 自动调度决策

| 任务级别 | 典型情况 | 调度方式 |
| --- | --- | --- |
| L1 | 单文件小改动、简单 Bug、文档修改、配置微调 | 主 Agent 单独完成 |
| L2 | 前后端联动、跨模块功能、独立测试或审查任务 | 主 Agent + 1–3 个子 Agent |
| L3 | 核心架构、安全/权限、数据库迁移、医疗/医保关键链路 | 主 Agent 统筹；按需启用架构、实现、QA、安全和代码审查 |

并行是否值得，必须同时满足：
1. 子任务有清晰、可独立验收的输出。
2. 子任务之间的前置依赖已消除，或已有稳定契约。
3. 默认共享当前项目工作区时，文件修改范围可明确划分且互不重叠；无法安全划分时串行。Worktree 不是并行的默认前提。
4. 并行节省的时间大于上下文协调和额外额度成本。

不满足时串行。默认同时最多 3 个子 Agent。

## 标准执行流程

1. 主 Agent 读取项目 `AGENTS.md`、Agency 路由、项目记忆和相关代码。
2. 主 Agent 输出内部任务计划：目标、验收标准、依赖、风险、Agent 角色、文件所有权和 Worktree 分配。
3. 先并行只读调研、架构评审、测试设计等不产生文件冲突的任务。
4. 默认所有写入 Agent 在当前项目工作区内工作；主 Agent 事先分配文件所有权，并要求 Agent 不越界、不覆盖他人未完成修改。保护用户已有未提交改动。
5. 有文件重叠或共享契约未定时，改为串行；不要让多个 Agent 同时改同一文件。
6. QA 和 Code Review 使用 `readonly: true`，独立检查实际 diff；需要新测试文件时向主 Agent 提交用例建议，由主 Agent 或指定实现 Agent 写入。
7. 主 Agent 汇总报告、解决发现的问题、执行完整测试与 `agency check`。
8. 最终由主 Agent 验收。未经用户明确授权，不提交、不推送、不合并。

## Cursor 功能使用边界

- **Subagents**：自定义子 Agent 文件不会强制模型每次都调用；总控规则要求主 Agent 按复杂度阈值主动判断是否委派。
- **Agents Window / `/multitask`**：适合同时处理多个独立请求；普通任务不要求用户每次手动输入命令。
- **Worktree**：仅作例外隔离机制，不是并行默认模式。只有必须隔离比较不同实现，或文件所有权无法避免冲突时才考虑；主 Agent 必须先向用户说明原因、具体位置、分支策略和后续整合方式并获得明确确认。
- **Best-of-N**：同一问题需要比较多个实现方案时才使用，不作为常规多 Agent 开发方式。

## 额度与成本

子 Agent 使用 Cursor 可用模型与账户资源，具体模型选择、请求计费和额度策略受 Cursor 计划及版本影响。并行不会增加订阅额度，反而可能更快消耗请求/额度。默认 1–3 个子 Agent；低价值任务不并行。

DSH 仍作为独立备用工具。安装 Cursor 子 Agent 配置不会让 DSH 自动接入 Cursor 的 Task/Subagent Runtime；如需跨工具协作，必须另行实现并验证 CLI/ACP 桥接，不在本方案范围内。

## 安装与更新

新项目执行：

```bash
agency init /path/to/project
```

已接入 Agency 的项目执行同一命令即可补装或更新 Agency 管理的 Cursor 子 Agent。安装器：
- 新文件不存在时安装；
- 带 `agency-managed: cursor-agent` 标记的文件按中央版本更新；
- 已存在但不带该标记的同名文件保留，不覆盖，并提示手工合并。

Cursor 仅在当前版本支持自定义 Subagents 时加载这些配置。安装后新开 Agent 会话；若未识别，先确认 Cursor 版本、项目根目录是否正确以及 `.cursor/agents/` 是否位于 workspace root。

## 验收清单

- [ ] 项目根目录存在 4 个 Agency 管理的 `.cursor/agents/*.md` 文件。
- [ ] `code-reviewer` / `qa-reviewer` 在 Cursor Runtime 中显示为只读角色，不能编辑文件或执行状态变更型 Shell 操作。
- [ ] 本机 Read Access = Workspace，运行在带 Sandbox 的 Allowlist 模式。
- [ ] 一个简单 L1 任务不会无意义地启动子 Agent。
- [ ] 一个前后端独立任务在共享工作区按不重叠文件所有权合理并行，文件范围不重叠。
- [ ] QA / Code Review 基于实际 diff 给出证据，不修改文件。
- [ ] 主 Agent 检查所有结果并运行项目测试与 Agency 门禁。
- [ ] 子 Agent 不自行提交、推送或合并。
