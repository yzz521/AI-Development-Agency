# Codex 接入指南

## 1. 定位

Codex 作为主要 Coding Agent 时：

> **Codex 负责执行代码任务，AI Development Agency 负责提供角色、规则、工作流和项目上下文。**

## 2. 推荐结构

中央 Agency：

```text
~/ai/AI-Development-Agency/
├── AGENTS.md
├── agents/
├── rules/
├── workflows/
├── context/
├── contracts/
├── artifacts/
└── validation/
```

实际项目：

```text
your-project/
├── AGENTS.md
├── src/
└── ...
```

## 3. 项目 AGENTS.md

项目根目录的 `AGENTS.md` 是进入项目后的第一入口。

它应该告诉 Codex：

1. 当前项目是什么。
2. 使用什么技术。
3. Agency 在哪里。
4. 当前项目优先使用哪些 Agent / Rule。
5. 如何运行测试和构建。
6. 有哪些项目特殊约束。

不要把整个 Agency 复制进项目。

## 4. 推荐启动方式

进入项目后直接下任务。Codex 会读根目录 `AGENTS.md` 里的规范路由段。

不要要求用户先执行 `agency use`。需要核对命中结果时才用：

```bash
agency route --task "新增医保审核规则配置的查询接口"
```

## 4.1 项目长期记忆

项目初始化后会有本地 `.ai/memory/`。Codex 通过项目根目录 `AGENTS.md` 和 `.agents/skills/agency-memory/SKILL.md` 自动使用它：

- 开始实质任务时，先读 `WORKSPACE_MEMORY.md`，再按当前任务读取相关详细记录。
- 任务结束时由 Agent 自行判断是否产生可复用知识；有则调用本地记忆 CLI 保存，无则不写记录。
- 记忆不提交 Git，不保存原始对话或密钥、客户/患者敏感信息。
- 这是指令与 Skill 驱动的自动流程；不宣称 Codex 在所有版本中都存在与 Cursor 相同的 SessionStart/Stop Hook。

## 5. Java 任务示例

```text
请按照 AI Development Agency 的 Java 后端工程师角色完成：

新增“医保审核规则配置”的查询接口。

要求：
1. 先分析现有代码。
2. 使用项目已有 DTO / Service / Mapper 模式。
3. 遵守 rules/java.md。
4. 如果涉及数据库，再读取 SQL Server Agent 和规则。
5. 完成后补测试并进行代码自检。
```

推荐加载：

```text
agents/backend/java-developer.md
rules/java.md
```

复杂任务再增加：

```text
agents/backend/java-architect.md
agents/database/sqlserver-dba.md
agents/healthcare/medical-insurance-reviewer.md
```

## 6. 原则

不要每个任务都加载全部 Agent。

优先：

```text
任务
 ↓
最小必要 Agent
 ↓
对应 Rule
 ↓
真实代码
```
