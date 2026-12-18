# Cursor 接入指南

## 定位

Cursor 负责执行；Agency 负责规范。用户直接下任务，**不必先跑 `agency` 命令**。

## 自动生效的三层（均可提交进业务仓库）

| 层 | 文件 | 作用 |
| --- | --- | --- |
| 常驻 | 根目录 `AGENTS.md` 文首钉死段 + 规范路由段 | 截断时仍能看到最短总控 |
| 常驻 | `.cursor/rules/agency-router.mdc`（`alwaysApply: true`） | 钉死段 + 压缩摘要 |
| 按任务 | `.agents/skills/agency-route/` | description 匹配写代码任务 |
| 会话内拦截 | `.cursor/hooks.json` + `.cursor/hooks/agency-stop.sh` | Agent 想结束时跑增量门禁；通过后若没有 feedback 回执，再追问一次自检 |

写入方式（每个项目一次）：

```bash
agency init /path/to/project --with-gate   # 一步到位：软链 + AGENTS.md + 全部技能 + 门禁

# 或分两步（想先只装规范、稍后再开门禁）
agency route --install /path/to/project    # 常驻摘要 + 全部技能
agency check --install /path/to/project    # git hook + CI + Cursor sessionStart/stop hook
```

按该项目技术栈裁剪摘要。之后 clone 仓库的同事无需再装 CLI 也能自动路由。

## Agent 会话内拦截（stop hook）

git hook 拦的是"提交"，拦不住"AI 说做完了其实没过门禁"——这是两件不同的事。

`agency check --install` 会写入 `.cursor/hooks.json`：

```json
{
  "version": 1,
  "hooks": {
    "stop": [{ "command": ".cursor/hooks/agency-stop.sh", "timeout": 120, "loop_limit": 3 }]
  }
}
```

安装 `agency check --install` 后，会话开始时 `sessionStart` 尝试读取并注入 `.ai/memory/WORKSPACE_MEMORY.md` 摘要。该 Hook 作为加速层，不替代根目录规则与 Skill 的主动读取要求；若特定 Cursor 版本没有把 Hook 输出送入模型，Agent 仍应按项目规则读取记忆文件。Agent 想结束一轮时，stop hook 先跑 `agency check`；有 FAIL 就优先修复。门禁通过后，若这是刚做完的研发任务且缺少 `agency-feedback:` 或 `agency-memory:` 回执，会合并追问一次收尾自检。

防打扰：

- 门禁只在 `git status` 有未提交改动时跑；
- 只在 `result=FAIL` 时介入门禁，环境错误不挡后面的反馈自检；
- 反馈自检只在「有未提交改动」或「HEAD 提交在最近 15 分钟内」时追加；纯问答不追加；
- 转录最近内容已同时包含 `agency-feedback:` 和 `agency-memory:` 回执，或同一个转录大小已经追问过，就不再发；
- `loop_limit: 3` 给一次门禁修复和一次反馈自检留位置。

已有 `.cursor/hooks.json` 时安装器会用 Python 标准库合并 Agency 的 `sessionStart` 与 `stop` 项，保留其它 hook；未安装 Python 3 时不会覆盖原配置，会提示手工合并。

排查：Cursor 的 `Customize → Hooks` 面板可看加载状态与执行日志；project hooks 需在
trusted workspace 中生效，路径相对项目根（`.cursor/hooks/xxx.sh`，不是 `./hooks/xxx.sh`）。

## 不要做的

- 不要把全部 31 个 Agency 角色 Prompt 原样复制进 `.cursor/agents/`；`agency init` 只安装 4 个精简、职责清晰的 Cursor 原生适配 Agent。
- 不要把 `rules/` 全文 alwaysApply。
- 语言细则：写代码时打开命中规则原文（`opened=`）；摘要只负责触发。强制层仍是 `agency check`。

## 与 CLI 的关系

`agency route` 只是同一张 `routes/table.tsv` 的检查器。智能体读 `AGENTS.md` / mdc / 技能即可工作。

强制层与工具无关：`agency check --install` 写入 hook + CI，只卡增量。见 `contracts/check-contract.md`。


## Cursor 原生多 Agent（自动按任务启用）

Agency 通过项目根目录 `.cursor/agents/*.md` 提供轻量角色定义。Cursor 会根据每个 Agent 的 `description` 判断是否委派；主 Agent 仍负责任务拆解、依赖协调、整合和最终验收。

`agency init <项目目录>` 会把中央 Agency 管理的子 Agent 安装到项目的 `.cursor/agents/`。已有同名且带 `agency-managed: cursor-agent` 标记的文件会更新；用户自建同名文件不会覆盖。

默认角色：
- `backend-implementer`：独立后端实现
- `frontend-implementer`：独立前端实现
- `qa-reviewer`：测试设计与验证
- `code-reviewer`：只读代码审查

调度策略、并行阈值、文件隔离和验收边界见 [../docs/cursor-multi-agent.md](../docs/cursor-multi-agent.md)。

### 重要边界

- 简单任务由主 Agent 独立完成，不为了并行而并行。
- 默认共享当前项目工作区，不因启用并行自动创建 Worktree 或同级目录。主 Agent 必须先分配不重叠的文件所有权；只读任务可并行，写入范围重叠或接口未定时串行。
- 子 Agent 不得擅自创建 Worktree、切换分支、覆盖其他 Agent 的未完成改动或清理用户已有修改。Worktree 仅在确实无法安全划分文件范围、或需要隔离比较同一模块的不同实现时申请；必须先向用户说明路径和整合方式并获得确认。
- 子 Agent 默认继承父 Agent 模型与当前 Cursor 账号额度；并行会增加总请求/额度消耗，不会创造新额度。
- DSH 不会因为安装这些文件就自动成为 Cursor 子 Agent；它仍是独立备用工具，除非另行配置并验证外部调用桥接。
- Cursor Agents Window 的 `/multitask` 是显式并行入口；普通会话中的自动委派依赖 Cursor 当前版本提供的 subagent/Task 能力。若运行环境不支持，主 Agent 必须退化为串行，不得声称已并行。
