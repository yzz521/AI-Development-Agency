# DeepSeek Harness 接入指南

## 1. 定位

DeepSeek Harness 更适合作为：

- DeepSeek 模型调用层
- Tool / MCP 能力层
- Agent 能力承载层
- 本地或自定义 AI 工作流的基础设施

推荐架构：

```text
AI Development Agency
        ↓
Agent Prompt / Rule / Workflow / Evolution
        ↓
DeepSeek Harness
        ↓
DeepSeek Model + Tools / MCP
        ↓
真实项目
```

## 2. 日常使用（每次会话）

在 DeepSeek Harness 中开始任何项目任务前：

1. 读取项目 `AGENTS.md`（项目会声明 `.ai/agency` 稳定入口）。
2. 读取 `.ai/agency/AGENTS.md`（总控规则）。
3. 用 `agency use <agent>` 或直接读取 `agents/<domain>/<role>.md` 加载角色。
4. 按角色"开始工作前必须读取"清单加载 `rules/` 与 `context/`。
5. 执行任务。收尾按 `skills/agency-feedback/SKILL.md` 自检：有真实缺口、过时或违反才运行 `agency feedback`；没有问题不写反馈。最后一行写 `agency-feedback: checked=yes recorded=<path|none>`。

任务完成后（自进化闭环）：

- 有真实问题时，由 Agent 自己运行 `agency feedback --kind <type> --detail "..." --project <项目> --rule <规则>`，不要把命令丢给用户。
- 发现规则缺口并达到阈值后，用 `agency propose --type <type> --title "<标题>" --evidence "..."` 创建提案。
- 每周用 `agency review` 生成本轮评审简报，交由 agency-curator 处理。

## 3. 具体示例（Javert 项目）

```text
项目: javert（Java 23 / Spring Boot / SQL Server / Vue 3）
入口: AGENTS.md → .ai/agency/AGENTS.md
角色: .ai/agency/agents/backend/java-developer.md
规则: .ai/agency/rules/java.md + rules/sqlserver.md + rules/global.md
流程: workflows/feature-development.md（或 bug-fixing.md）
进化: 收尾自检；有真实问题才 agency feedback，并给出 agency-feedback 回执
```

## 1.1 项目长期记忆

项目初始化后，记忆存放在项目本地 `.ai/memory/`，所有能读取项目文件的模型共享同一份记录。每次实质任务开始，Harness 应让 Agent 读取 `WORKSPACE_MEMORY.md` 与相关记录；任务结束时自动提炼并保存新的已确认决策、约束、事实、修复或交接。使用 `agency-memory` Skill，不要求用户每次手动输入命令。

本地记忆默认不提交 Git，不保存原始对话、凭据或患者/客户敏感信息。Harness 若没有生命周期 Hook，自动化由项目指令和 Skill 驱动，不能声称有硬件级/运行时强制拦截。

## 2. 核心原则

不要把：

```text
AI Development Agency
```

改造成 DeepSeek Harness 专属 Prompt 格式。

应该保持：

```text
Agency = 通用角色定义
Harness = 运行与工具能力
```

这样以后替换模型或运行框架时，不需要重新设计 Agent。

## 3. 推荐加载顺序

一个开发任务：

```text
AGENTS.md
  ↓
Agent Definition
  ↓
Rule
  ↓
Context
  ↓
Code
```

例如 Java：

```text
agents/backend/java-developer.md
rules/java.md
context/technology-stack.md
```

## 4. Tool / MCP

当任务需要：

- Git
- 数据库
- 文件系统
- API
- 企业内部 MCP

建议：

```text
Agent
  ↓
Tool / MCP
```

而不是把工具使用说明大量复制到每个 Agent。

工具能力属于 Harness / Runtime。

角色决策属于 Agency。

## 5. 注意事项

医疗场景不要因为模型可以调用工具，就允许 Agent：

- 自动修改生产数据库
- 自动执行破坏性 SQL
- 自动发布
- 绕过人工审批

高风险操作必须受到项目权限和安全机制约束。
