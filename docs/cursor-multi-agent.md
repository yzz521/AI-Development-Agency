# Cursor 原生多 Agent 协作规范

## 目标

不引入 Orca 或独立编排服务，直接使用 Cursor 当前版本提供的 Subagents、Agents Window、Worktrees 能力。用户正常描述需求后，主 Agent 根据任务复杂度自动决定是否委派；简单任务不启动子 Agent。

## 组件与职责

- **主 Agent（Orchestrator）**：唯一任务负责人。负责理解需求、读取项目规范、风险分级、拆分任务、定义接口和文件所有权、协调依赖、整合 diff、执行最终验收。
- **backend-implementer**：只实现分配范围内的后端任务。
- **frontend-implementer**：只实现分配范围内的前端任务。
- **qa-reviewer**：独立设计/执行测试，默认不修改生产代码。
- **code-reviewer**：只读审查实际 diff，提供带文件和行号的证据。

Cursor 子 Agent 定义位于项目根目录 `.cursor/agents/*.md`。Cursor 官方说明：自定义子 Agent 由独立 Markdown 文件定义，可配置角色提示、工具和模型；具体能力以安装版本为准。

## 自动调度决策

| 任务级别 | 典型情况 | 调度方式 |
| --- | --- | --- |
| L1 | 单文件小改动、简单 Bug、文档修改、配置微调 | 主 Agent 单独完成 |
| L2 | 前后端联动、跨模块功能、独立测试或审查任务 | 主 Agent + 1–3 个子 Agent |
| L3 | 核心架构、安全/权限、数据库迁移、医疗/医保关键链路 | 主 Agent 统筹；按需启用架构、实现、QA、安全和代码审查 |

并行是否值得，必须同时满足：
1. 子任务有清晰、可独立验收的输出。
2. 子任务之间的前置依赖已消除，或已有稳定契约。
3. 文件修改范围可分离，或使用独立 Worktree。
4. 并行节省的时间大于上下文协调和额外额度成本。

不满足时串行。默认同时最多 3 个子 Agent。

## 标准执行流程

1. 主 Agent 读取项目 `AGENTS.md`、Agency 路由、项目记忆和相关代码。
2. 主 Agent 输出内部任务计划：目标、验收标准、依赖、风险、Agent 角色、文件所有权。
3. 先并行只读调研、架构评审、测试设计等不产生文件冲突的任务。
4. 接口契约和文件边界明确后，再并行前后端实现。每个写入 Agent 只能修改分配文件。
5. 有文件重叠或共享契约未定时，改为串行；不要让多个 Agent 同时改同一文件。
6. 实现完成后，QA 和 Code Review 独立检查实际 diff；Review Agent 默认只读。
7. 主 Agent 汇总报告、解决发现的问题、执行完整测试与 `agency check`。
8. 最终由主 Agent 验收。未经用户明确授权，不提交、不推送、不合并。

## Cursor 功能使用边界

- **Subagents**：适合在一个主会话中委派独立研究、实现或审查工作。自定义角色文件不会强制模型每次都调用；总控规则要求主 Agent 按上述阈值主动判断。
- **Agents Window / `/multitask`**：Cursor 3.2 的 Agents Window 支持异步子 Agent 并行拆解任务。需要并行处理多个独立请求时使用；普通任务不要求用户每次输入该命令。
- **Worktree**：用于需要独立 Git 工作区的并行写入任务。不要假设普通 Subagent 自动拥有独立 Worktree。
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
- [ ] 新会话中 Cursor 能识别子 Agent 名称与描述。
- [ ] 一个简单 L1 任务不会无意义地启动子 Agent。
- [ ] 一个前后端独立任务能合理拆分并行，且文件范围不重叠。
- [ ] QA / Code Review 能基于实际 diff 给出证据，不修改业务代码。
- [ ] 主 Agent 检查所有结果并运行项目测试与 Agency 门禁。
- [ ] 子 Agent 不自行提交、推送或合并。
