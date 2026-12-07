# Agency Project Memory

## 目标

在同一个项目目录中，让 Cursor、Codex、Claude Code、DeepSeek Harness 等遵循项目指令的智能体共享稳定的项目经验。记忆由项目本地文件承载，不依赖某一个模型厂商或云端向量数据库。

## 工作方式

```text
打开项目 / 开始会话
  ├─ Cursor sessionStart hook 注入 WORKSPACE_MEMORY.md 摘要
  └─ 其它工具按根目录 AGENTS.md + agency-memory Skill 自动读取
             ↓
      根据当前任务读取相关详细记录
             ↓
      Agent 执行、验证并识别长期有效的信息
             ↓
      任务结束自动判断是否值得沉淀
             ↓
      agency memory save（Agent 内部执行，不要求用户输入）
             ↓
      原子写入独立记录 + 重建索引
```

语义提炼由当前 Agent 完成；Shell CLI 只负责校验、去重、持久化和索引，不尝试用正则从原始对话猜测语义，也不收集整段转录。

## 项目文件布局

```text
.ai/memory/
├── .gitignore
├── WORKSPACE_MEMORY.md
├── bin/
│   └── agency-memory.sh
└── records/
    ├── decision/
    ├── architecture/
    ├── constraint/
    ├── fact/
    ├── fix/
    ├── workflow/
    └── handoff/
```

- `.ai/memory/.gitignore` 默认忽略记忆目录内所有文件，避免把内部项目事实、客户信息或其他内容误提交到 Git。
- `WORKSPACE_MEMORY.md` 是限量索引；详细证据在独立 Markdown 记录中。
- 每条记录带类型、状态、时间、来源和内容指纹。
- 写入先使用临时文件，再原子重命名；并发写入由目录锁串行化。
- 相同类型、可信状态与内容指纹的记录会去重；同一结论从 unverified 升级为 verified 时会保留独立的状态记录。索引保留最近 80 条；原始记录不因索引压缩而删除。

## 记忆类型与可信状态

| 类型 | 保存内容 |
| --- | --- |
| decision | 已确认的技术或产品决策及原因 |
| architecture | 模块边界、依赖关系、数据流 |
| constraint | 用户确认且未来任务仍适用的约束 |
| fact | 当前代码/配置/测试核实的事实 |
| fix | 根因、修复方式、回归验证 |
| workflow | 项目中稳定有效的操作流程 |
| handoff | 未完成事项、风险与后续步骤 |

| 状态 | 含义 |
| --- | --- |
| verified | 有当前代码、测试、用户确认或其他证据 |
| unverified | 推断、猜测或仍待确认 |
| historical | 已被替代，仅用于历史追溯 |

当前仓库与本轮用户要求优先于旧记忆。旧记录不应被当作不可变事实。

## 自动化触发

### 通用层

`.agents/skills/agency-memory/SKILL.md` 要求智能体在实质任务开始时读取索引及相关记录，并在收尾时判断是否需要保存。项目根目录 `AGENTS.md` 同时包含常驻提醒，避免仅依赖 Skill 自动匹配。

### Cursor

Cursor Hook 作为启动加速和结束兜底；项目根目录指令与 Skill 才是跨工具的基础保障。不同 Cursor 版本可能存在 Hook 输出上下文未及时进入模型的情况，因此会话开始后仍应按项目规则读取索引。

`agency check --install` 安装：
- `.cursor/hooks/agency-memory-start.sh`：`sessionStart` 时读取并注入限长记忆摘要；
- `.cursor/hooks/agency-stop.sh`：任务结束时，如缺少记忆回执，会通过 follow-up 要求 Agent 完成语义自检与保存；
- stop hook 与已有的 agency-feedback 检查共用收尾提醒，不以两个独立追问打断同一轮任务。

已有自定义 `.cursor/hooks.json` 会通过合并方式保留原有 hook，不覆盖用户配置。

### 其它工具

Codex、Claude Code、DeepSeek Harness 等通过项目根目录指令和厂商中立 `.agents/skills/` 共享同一份记忆。当前版本不假设它们都支持相同生命周期事件；有 SessionStart/Stop hook 的运行环境可按对应适配器增加钩子。没有生命周期 hook 的工具由根指令和 Skill 提醒 Agent 执行，不声称具备硬拦截能力。

## 安全与边界

- 默认本机持久化，不自动上传，不提交 Git。
- 不保存原始对话、整段日志、密钥、口令、访问令牌、私钥、患者/客户个人信息或其他敏感内容。
- CLI 拒绝一部分高置信凭据模式；这是纵深防护，不是完整 DLP。
- CLI 不自动将未经模型判断的文本写为长期记忆。
- 不引入向量数据库或额外服务；当前使用 Markdown 索引和全文搜索，足以覆盖早期项目记忆需求。
- 不提供跨设备同步。用户需要同步时，应单独设计经过脱敏和筛选的共享方案，而不是直接提交完整本地记忆。

## 命令

```bash
agency memory init
agency memory status
agency memory context
agency memory search "关键词"
agency memory compact

# Agent 在任务结束时内部调用；用户无需手动执行
agency memory save --type decision --title "规则引擎快照不可变" \
  --status verified \
  --content "规则快照构建后不可原地修改；证据：RuleSnapshot 实现和相关测试。" \
  --source "规则查询接口任务"
```

详细技能流程见 `skills/agency-memory/SKILL.md`。
