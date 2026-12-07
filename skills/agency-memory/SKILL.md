---
name: agency-memory
description: Every substantive task in a project with .ai/memory: read relevant project memory before work, then automatically distill and save durable verified decisions, constraints, facts, fixes or handoffs at task close. Never ask the user to run a memory command.
---

# Agency Project Memory — 自动读取与自动沉淀

## 触发范围

进入一个已接入 Agency 的项目，或执行分析、设计、编码、排障、Review、重构、文档和交接等实质任务时，本技能默认生效。它是项目跨会话、跨模型共享记忆的读写流程，不是规则反馈（后者由 `agency-feedback` 负责）。

## 开始任务：自动读取

1. 读取 `.ai/memory/WORKSPACE_MEMORY.md`。文件不存在时，视为项目尚无长期记忆，不要猜测历史决策。
2. 根据当前任务关键词，打开索引中相关的 `records/**/*.md` 详细记录；不要把全部历史记录塞进上下文。
3. 区分状态：
   - `verified`：有代码、测试、用户确认或其他明确证据支持。
   - `unverified`：尚未验证的推断或待确认项。
   - `historical`：已被新事实替代或仅保留作历史追溯。
4. 旧记录与当前代码、配置、测试结果或用户本轮明确要求冲突时，以当前事实为准，并在收尾修订/补充记忆。

## 执行期间：只识别可复用信息

记录候选限于：
- 项目架构、模块边界、数据流和关键依赖；
- 用户明确确认且未来任务仍有效的约束；
- 经代码或测试核实的关键技术事实；
- Bug 根因、真实修复方式及验证结果；
- 未完成事项、风险和下一步交接。

普通聊天、一次性操作、未证实推断、临时调试噪声不进入长期记忆。

## 结束任务：自动提炼并保存

1. 回看本次变更、测试结果和已确认结论，判断是否产生了新的、未来任务有用的知识。
2. 有价值且尚未记录：调用本项目本地记忆 CLI 保存，**不要求用户输入命令或确认**：

```bash
agency memory save --type <decision|architecture|constraint|fact|fix|workflow|handoff> \
  --title "简洁标题" --status <verified|unverified|historical> \
  --content "提炼后的独立结论、依据和适用范围" --source "本次任务"
```

若 `agency` 不在 PATH，直接调用 `.ai/memory/bin/agency-memory.sh save ... --dir .`。若中央 CLI 可用，也可调用 `.ai/agency/scripts/memory.sh save ... --dir .`。

3. 没有值得长期保存的新内容时，不创建空记录、不重复保存，只报告 `saved=none`。
4. 记录必须可独立理解，写清适用范围及证据。不要复制整段对话、完整日志、整个文件或大段 diff。
5. 不得保存密钥、密码、访问令牌、私钥、患者/客户个人信息或其他敏感数据。CLI 会拦截部分明显凭据模式；这不能替代 Agent 的主动脱敏。
6. 不能确定的内容标为 `unverified`；被新事实取代的记录标为 `historical`，不要悄悄把推断写成事实。
7. 只有确实写入或命中完全重复记录后，才报告对应记录路径；失败时如实说明，不得声称保存成功。

## 退出回执

完成实质任务后，最终回复最后一行必须是：

```text
agency-memory: checked=yes saved=<.ai/memory/records/...md|none>
```

- 有新记忆：填真实记录路径。
- 无新记忆：填 `none`。
- 保存失败：填 `none`，并在正文说明失败原因。
- 不要把记忆自检与 `agency-feedback:` 规则反馈回执混为一谈。

## 边界

- 记忆是上下文，不是权威事实来源；当前仓库和本轮证据优先。
- 记忆保存在项目本地 `.ai/memory/`，默认由目录内 `.gitignore` 排除，不提交到 Git。
- 不创建云端服务，不上传原始对话，不改变项目技术栈。
