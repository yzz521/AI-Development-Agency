# Changelog

## v2.12.2（2026-12-30）

**多 Agent 工作区策略校验一致性修复（PATCH）**

- 将实现 Agent 的能力清单从“并行写入必须专用 Worktree”修正为“共享工作区优先，必要时由主 Agent 管理并分配已获批准的 Worktree”。
- 强化 `agent-policy-check.sh`：校验实现 Agent 的工作区默认策略、文件所有权边界、不得自行创建 Worktree，以及不得自行提交 / 推送 / 合并。
- 保留只读 QA / Code Review 的 Runtime 权限校验；不改变现有 Cursor 并行执行策略。


## v2.12.1（2026-12-22）

**增量门禁执行诊断与 Stop Hook 重复检查控制（PATCH）**

- `agency check` 在扫描前一次性过滤排除路径和注释行，减少规则热循环中的重复判断。
- 增加收集 / 预过滤 / 规则扫描进度，以及行数、文件数和阶段耗时汇总；规则判定标准不变。
- Cursor Stop Hook 按工作区内容指纹缓存成功结果，并用项目级锁避免并发重复扫描；失败与异常不缓存，过期锁可恢复。
- Windows 无法创建原生软链接时，跳过依赖该能力的 `agency sync` 集成测试；Unix CI 仍执行完整测试。
- 补充 Stop Hook 异常退出码回归测试。
- 新增 Git 可执行权限检查，确保 CLI 入口脚本与 Git Hook 模板的 100755 模式不会在提交 / 合并时丢失；将 check.sh、feedback.sh、route.sh 恢复为可执行。
- 修复 Stop Hook 自测中异常门禁状态污染后续多行 JSON 用例的问题。

## v2.12.0（2026-12-22）

**新增项目增量补充命令 `agency sync`（MINOR）**

- 为已接入项目新增 `agency sync [dir]`：拉取中央仓库更新后，只补装项目中缺失的 Skill 和 Cursor Agent。
- 刷新项目中 Agency 管理的路由 / 固定规则区块，使新增路由与规则摘要生效；项目自定义正文保持不变。
- 增量模式不更新任何已存在的 Skill / Cursor Agent，即使其带有 Agency 管理标记；自定义同名资源和符号链接均保留。
- 不创建或修复项目 `.ai/agency` 链接，不安装 Git Hook / CI 门禁；首次接入或完整刷新仍使用 `agency init`。
- 增加增量安装、已有资源保护与 CLI 路由回归测试。

## v2.11.0（2026-12-18）

**Agent 权限策略、确定性 Evaluation 与结构化任务证据（MINOR）**

- Cursor 只读 Review / QA 子 Agent 增加运行时 `readonly: true`；实现 Agent 显式 `readonly: false`。共享工作区是并行默认模式，由主 Agent 按不重叠文件所有权分配写入；Worktree 仅用于确有隔离需要的例外场景。
- 新增 Agent 能力清单与策略校验，防止只读角色的 Runtime frontmatter 与说明发生漂移；补充 Cursor Read Access / Sandbox 的用户侧设置边界。
- 新增确定性路由 Evaluation 用例，检查预期路由 ID、风险等级和规则命中；纳入 `agency validate`。
- 新增 `agency evidence record` / `agency evidence report`，结构化保存任务结果、Agent 数、并行度、人工介入、验证、Review、耗时与已知成本。
- 任务证据采用追加式不可覆盖记录；明确当前数据为人工自报，不声称平台遥测或 LLM 行为质量基准。
- 更新 Cursor 多 Agent、任务单、Agency CLI、README 与总控规则。
## v2.10.0（2026-12-18）

**安装安全、规范生成一致性、SQL 方言识别与反馈同步可见性（MINOR）**

- 新增统一的 Agency 资源同步器：仅更新内容未被修改的受管目录；识别旧版未标记副本；保留自定义 Skill、符号链接和本地修改。
- 增加受管资源覆盖回归测试，并纳入 `agency validate`。
- 路由安装器与门禁安装器统一使用安全同步器，避免重复初始化删除用户 Skill。
- SQL 路由默认使用数据库无关规则；仅在项目上下文明确 SQL Server 时附加 SQL Server 专用规则。
- 新增 SQL Developer 角色与通用 SQL 规范；文件类型不再直接推断 SQL Server。
- 新增生成文件一致性检查，防止路由表、AGENTS.md、项目模板与 Cursor 规则之间漂移。
- 自进化反馈输出本地 / 已提交 / 待推送 / 已同步状态；不会未经用户授权自动发布可能包含敏感信息的反馈。
- 更新日常手册中的门禁默认项说明；GitHub Actions 固定到已验证的不可变 SHA，并增加并发取消和超时。

## v2.9.1（2026-12-18）

**Cursor 多 Agent 工作区策略修正：共享工作区优先（PATCH）**

- 修正多 Agent 并行规则：默认在当前项目工作区协作，不因并行自动创建 Git Worktree 或同级目录。
- 主 Agent 必须在委派前划分文件所有权；只读任务可并行，写入任务仅在文件范围不重叠、接口契约明确时并行；冲突范围串行或由主 Agent 统一修改。
- Worktree 降为例外隔离机制：仅在无法通过文件所有权安全并行或需要比较同一模块的不同实现时申请；创建前必须向用户说明路径、分支、整合与清理方式并获得确认。
- 明确子 Agent 不得擅自创建 Worktree、切换分支、覆盖其他 Agent 的未完成修改或清理用户已有改动。
- 同步更新 `AGENTS.md`、Cursor 多 Agent 文档、Cursor 接入指南、README 和子 Agent 角色边界。

## v2.9.0（2026-12-18）

**Cursor 原生多 Agent 自动协作适配（MINOR）**

- 新增项目级 Cursor 子 Agent：后端实现、前端实现、QA、只读代码审查。
- `agency init` 自动将 Agency 管理的子 Agent 安装到项目根目录 `.cursor/agents/`；仅更新带 Agency 管理标记的文件，不覆盖用户自定义 Agent。
- 总控规则增加任务复杂度阈值、并行/串行判定、文件所有权、最大并发数、失败退化和主 Agent 验收要求。
- 新增 Cursor 多 Agent 使用与排错文档；明确 DSH 不会自动变成 Cursor 子 Agent，且多 Agent 不会增加订阅额度。
- 不引入 Orca 或独立编排运行时。


## v2.8.0（2026-12-17）

**工程架构、接口治理与生产质量规范增强（MINOR）**

- 新增架构、API 契约、缓存并发、系统可靠性、测试策略和可观测性六份条件加载规则。
- 新增设计模式参考手册，说明常见模式的适用边界和替代方案。
- 扩展 SQL Server 事务、一致性、乐观 / 悲观并发控制、软删除、读写分离和版本化迁移要求。
- 更新总控摘要、任务关键词路由、README 和规则清单；新增路由自测及规则文件存在性校验。
- 规则按任务按需加载；不新增常驻硬规则，不修改 CLI / Evolution 核心实现，也不将架构决策类规则强行转换为静态机检。

## v2.7.0（2026-12-10）

**UI/UX 交互体验与视觉工程标准（MINOR）**

- 新增 `rules/ui-ux-design.md`，覆盖交互精度、响应与动效、状态连续性、架构可靠性、认知与信息架构、视觉感知、人体工学、排版、无障碍、AI 交互、容错与设计伦理。
- 将基础要求、场景启发和可选技术分层，避免机械套用 44px、400ms、CRDT、FLIP、虚拟化等原则或技术。
- 新增 `ui-ux` 任务关键词路由，自动加载 UI/UX 规范并选择现有 UI Designer、UX Designer 与 Design Reviewer。
- 三个设计 Agent 补充规则必读要求；新增 `ui-ux-review` Skill，按证据和 P0—P3 影响等级输出审查结果。
- 更新总控路由摘要、技能目录、README、规则清单、日常手册和路由自测。


## v2.6.0（2026-12-10）

**Windows 原生 CLI（MINOR）**

- 保留 `scripts/agency.sh` 作为唯一命令实现。新增 `scripts/agency.cmd` 与 `scripts/install-cli.ps1`，让 PowerShell 5.1、PowerShell 7 和 CMD 都能直接执行 `agency`。
- 安装到 `%LOCALAPPDATA%\Programs\AI-Development-Agency\bin`，只修改当前用户 PATH，不重复添加，不改系统 PATH，不需要管理员。
- 自动查找 Git for Windows 的 Bash；找不到时说明安装地址、`AGENCY_BASH` 和不要使用 WSL 的 `System32\bash.exe`。
- Git Bash 中的 `./scripts/install-cli.sh` 在 Windows 上改为调用 PowerShell 安装器。macOS / Linux 仍安装原来的符号链接。
- 支持带空格和中文的路径，并传递原命令的退出码。仓库内 `agency.sh` 更新后，已安装的启动器直接执行新脚本。


## v2.5.0（2026-12-07）

**跨会话项目自动记忆（MINOR）**

- 新增 `agency memory`：项目本地 Markdown 记忆，支持 init / status / context / save / search / compact；按类型、可信状态与内容指纹去重，使用锁与原子写入，索引最多列出最近 80 条。
- `agency init` / `agency route --install` 初始化 `.ai/memory/` 并安装 `agency-memory` Skill；默认本地保存并由目录内 `.gitignore` 排除，不提交 Git。
- 任务开始自动读取项目索引与相关记录；任务收尾由 Agent 语义提炼可复用决策、架构、约束、事实、修复和交接，不采集原始转录。
- Cursor 增加 `sessionStart` 记忆摘要 Hook；`agency check --install` 合并已有 Hooks 配置并保留自定义项；Stop Hook 统一兜底检查 memory 与 feedback 两种回执。
- 增加记忆自测、安装回归测试和文档；拒绝一部分高置信凭据模式。禁止保存密钥、令牌及患者/客户敏感信息。
- 非 Cursor 工具依靠项目 AGENTS.md 与厂商中立 Skill 执行；不假设所有运行时都提供相同生命周期 Hook，也不宣称存在运行时强制保证。


## v2.4.1（2026-12-03）

**任务结束时看得到 agency-feedback 自检（PATCH）**

问题：v2.4.0 把收尾自检写成自动行为，但只放在靠后的条文和技能里，并要求没问题就不要告诉用户。Cursor stop hook 只在增量门禁 FAIL 时拽回 Agent；门禁通过，或提交后工作区已经干净，hook 直接放行。任务结束后既没有 `agency feedback`，也没有任何回执。

- 分析、设计、编码、Review、排障、文档任务的最后一行必须是 `agency-feedback: checked=yes recorded=<path|none>`。没有真实问题仍不写反馈文件，`recorded=none`。
- `templates/cursor-hooks/agency-stop.sh`：门禁 FAIL 仍优先；否则在有未提交改动或 15 分钟内刚提交、且转录最后一条没有回执时，追加一次反馈自检。纯问答不追加。同一转录大小只追问一次。
- `loop_limit` 从 2 调到 3，给一次门禁修复和一次反馈自检留位置。
- 钉死段、Evolution 规则、手册、Cursor 适配说明同步。已有 `.cursor/hooks.json` 的项目不会被 `--install` 覆盖，需要手工合并脚本并把 `loop_limit` 设为至少 3。

## v2.4.0（2026-11-20）

**自进化反馈采集与定期汇总自动化（MINOR）**

- `agency-feedback` 从用户手动触发改为 Agent 在每个任务收尾时自动检查；发现真实缺口、过时、违反或流程/上下文问题时自行调用 `agency feedback` 落盘，无问题不写反馈。
- 新增 `agency evolve` / `scripts/evolve.sh`，统计最近 N 天反馈，按 `rule_stale` 或累计 3 条可改进反馈触发评审。
- 新增每周 GitHub Actions 工作流，上传报告；达到阈值时创建 GitHub Issue，并避免存在未关闭提醒时重复创建。
- 更新 Evolution 治理规则、Curator、评审 Workflow、README 和日常手册。
- 保留边界：定时任务只做统计和提醒，不调用未配置的模型 API；语义归并由 Curator 完成；规则变更通过 PR，不自动合并。


## v2.3.1（2026-11-20）

**简单问题优先简答（PATCH）**

- 明确定义/概念类问题的默认回答长度为 1—3 句话，先讲清核心含义和用途。
- 只有确实有助于理解时才补充一个类比或关键区别；不主动罗列完整架构、角色、组件、通信方式和全部场景。
- 用户明确要求详细说明，或省略细节会造成明显误解时，再展开。
- 同步更新总控规则、README、规则清单和校验脚本，防止常驻摘要与规则正文不一致。

## v2.3.0（2026-11-20）

**沟通规则与个人偏好分层（MINOR）**

- 新增 `rules/communication.md`，进入 always 路由：回答先结论、减少套话与重复、使用易懂语言，并按任务复杂度控制输出长度。
- 新增 `profiles/default.md`，保存可选的个人沟通偏好；不把个人偏好强加给团队成员。
- 新增 `adapters/global-preferences.md`，说明项目级规则、工具用户级配置和独立聊天会话的生效边界。
- 更新总控摘要、路由表、规则清单、README 与适配器索引。
- 明确限制：GitHub 仓库中的规则文件不会自动改变未加载 Agency 的 ChatGPT / 独立会话行为。


所有规则/规范变更记录于此。版本语义见 `rules/evolution.md`（MAJOR=破坏性，MINOR=新增，PATCH=澄清/修正）。

## v2.2.0（2026-11-20）

**弹性汇报 + 文首钉死总控 + opened= 可核验（MINOR）**

合入 `cursor/elastic-report-and-route-pin-cb70` 分支（该分支原标 v1.7.0，与主线 v1.7.0 撞号；主线已到 v2.1.0，合入后顺延为本版）：

- 汇报按风险：L1 三行、L2 短汇报、L3 完整表。业务仓无规则缺口不写 `rule_applied` 走流程。
- `AGENTS.md` 文首钉死最短总控（`<!-- agency-pin:begin -->`），`--install` / `--refresh-docs` 写入；防长文被截断后路由整段消失。
- 写代码回执增加 `opened=`：必须是本会话打开过的语言/领域原文；探测 `opened=none`。CLI 打印 `opened=suggest:`。
- 存量：保持增量门禁；手册 §2.4 规定用 `agency check --all` 按月出台账，不按库龄自动 FAIL，不把 `--all` 接进 hook/CI。
- `scripts/route.sh` 的 `upsert_marked_section` 支持自定义标记对供 pin 段复用；CLI 回执打印 `opened=suggest:`。
- 不预先堆框架写代码技能。DeepSeek Harness 自动入口本版不做。

## v2.1.0（2026-11-03）

**code-review 增加技术栈规范逐条核对（MINOR）**

问题：用户质疑「我想的是 review 的时候，为什么改的是 catalog.tsv + check.sh 这几个文件？
code-review 对应 skill.md 不修改吗？」——v2.0.0 只加了语义维度和机器检查项，但
**review 流程本身没有「按 Java/SQL/Vue 规范逐条核对」这个动作**：SKILL.md 第 4 步只有
通用语义维度（正确性/事务/分层/结构/编码合理性…），code-reviewer 的必读清单里也没有
`rules/java.md` / `rules/sqlserver.md` / `rules/vue.md`，报告模板更没有规范核对的记录位置。
结果是 review 只跑 `agency check` + 凭经验看几眼，规则里写的东西大部分没被真正核对。

- `skills/code-review/SKILL.md` 流程从 6 步扩展为 8 步，插入两个必做步骤：
  **第 4 步「定技术栈 + 读规范全文」**——按 diff 文件扩展名映射到规则文件
  （`*.java`/`*.kt`→`rules/java.md`、`*.sql`/`*Mapper.xml`→`rules/sqlserver.md`、
  `*.vue`→`rules/vue.md`、`*.py`→`rules/python.md`，常驻 `rules/global.md` + `rules/security.md`），
  **读全文而不是摘要**（摘要省略判定标准和例外条件，只看摘要审不出细节违规）；
  **第 5 步「逐条核对规范」**——对每条规则给「符合 / 违反 / 不适用」结论，
  违反必须带 `文件:行` 证据，并明确「不允许因为规则太多就只看机器检查结果」。
  边界新增「不跳过规范核对」。
- `agents/quality/code-reviewer.md` 必读清单增加第 8 项「按 diff 技术栈读取对应规则全文」；
  工作方法从「第 0 步跑门禁 → 直接语义审查」改为「第 0 步门禁 → 第 1 步逐条核对规范
  → 第 2 步通用语义审查」；硬性约束新增「必须读规则全文逐条核对」；
  完成标准新增「diff 涉及技术栈的规则已逐条核对并给出结论」。
- `artifacts/templates/code-review.md` 新增第 5 节「技术栈规范核对」
  （5.1 核对范围表、5.2 违反项表、5.3 不适用项表、5.4 符合项汇总），
  原第 5-7 节顺延为 6-8；检查清单新增「技术栈规范核对（review 主体，不可跳过）」三项勾选；
  Decision 判据新增「规范核对发现阻塞级违反 → REQUEST_CHANGES」。
- `checks/catalog.tsv` 新增 3 条辅助机器检查项（定位是**减少人工核对量**，不是替代 review）：
  `java-log-getmessage`（on, warning）— 异常日志只打 `e.getMessage()` 丢掉堆栈，
  两步法排除 `log.error(e.getMessage(), e)` 带异常对象的合规写法；
  `vue-props-mutation`（on, warning）— `props.xxx =` 直接改 props，
  用 `[^=]` 排除 `==` / `===` 比较；
  `vue-template-role`（off, warning）— `v-if`/`v-else-if`/`v-show` 属性值里出现 `role`，
  误报面略宽故默认关，项目按需打开。
- `scripts/check.sh` 新增 `hit_java_log_getmessage`、`hit_vue_props_mutation`、
  `hit_vue_template_role` 三个引擎函数并在 `run_engine` 注册。
- `scripts/check-selftest.sh` 新增第 14-16 组用例，覆盖三个新检查项的命中与不误报两边。
- 不做的候选（降级为逐条核对时的人工判断）：Vue 路由懒加载（写法多样，误报面宽）、
  SQL LIMIT/OFFSET 无 ORDER BY（跨行判定，单行模式大量误报/漏报）、
  SQL CREATE INDEX 无 ONLINE（多行 DDL，几乎全漏报）、
  Java @Transactional 在 Controller（单行无法判断所在类）、
  Java 依赖方向（需跨文件分析 import 图）、文件大小阈值（需统计整文件行数）。

## v2.0.0（2026-11-03）

**代码审核维度增强：结构 / 位置 / 编码合理性（MAJOR）**

问题：用户反馈「希望能审核一下代码结构，位置，是否有编码不合理的地方？现在审核的不是太够」。
当前 code-review 的语义审查维度（6 个）侧重正确性、事务、分层、异步四态、过度设计、规则 gap，
对"代码结构合理性"、"文件位置/组织"、"编码合理性"三个维度覆盖不足或完全缺失。
机器检查项（24 条）也没有"组件直连 axios"、"async 内同步阻塞"等可零歧义判定的项。

本次是一次较大的审核维度扩展，按 `rules/evolution.md` 版本语义升 MAJOR。

- `rules/global.md` 新增第 9-10 条：代码放正确位置（跟随已有目录结构）、编码合理性
  （函数职责单一、重复逻辑提取但不提前抽象）。
- `rules/java.md` 新增第 19-20 条：包结构跟随已有分层（controller/service/repository/domain/dto），
  跨层类放独立包；单文件不超 500 行、单方法不超 80 行（人工参考阈值，非硬性门禁）。
- `rules/vue.md` 新增第 14 条：组件文件放正确目录（views/pages → components → components/base），
  单 .vue 文件不超 300 行。
- `rules/python.md` 新增第 15 条：模块文件放正确目录（api/service/dao/ai 各归其位），
  单 .py 文件不超 400 行。
- `checks/catalog.tsv` 新增 2 条机器检查项：
  `vue-component-axios`（on, warning）— 组件内直接 import axios/fetch，应走项目请求层；
  `py-async-sync-call`（on, warning）— async def 内调用同步阻塞库（requests/time.sleep）。
  另有 `java-transactional-controller` 候选项因单行增量模式无法零歧义判定所在类，未纳入机器检查，
  改为语义审查维度覆盖。
- `scripts/check.sh` 新增 `hit_vue_component_axios` 与 `hit_py_async_sync_call` 两个引擎函数，
  并在 `run_engine` 中注册。
- `skills/code-review/SKILL.md` 第 4 步语义审查从 6 个维度扩展为 9 个：
  新增「代码结构与文件位置」「编码合理性」「安全与越权」。
- `agents/quality/code-reviewer.md` 工作方法新增「代码结构与文件位置」「编码合理性」两个审查步骤，
  并给出具体审查要点（目录/包/层级、文件大小阈值、命名、重复代码、嵌套层级、异常策略一致性）。
- `artifacts/templates/code-review.md` 语义审查小节从 5 个扩展为 8 个：
  新增 5.4 代码结构与文件位置、5.5 编码合理性、5.8 安全与越权；
  检查清单同步新增 3 个勾选项。
- **注意**：新增检查项属行为收紧，已有项目升级后可能出现新的 FAIL（vue-component-axios、
  py-async-sync-call），属预期。升级方式：`agency update` + `agency check --install <项目>`。

## v1.9.0（2026-10-30）

**技术栈设计边界补全：事务 / 异常 / 并发 / 越权 / 依赖（MINOR）**

问题：除 `spring-boot-configuration.md`（1213 行）外，各技术栈规则只有 20-35 行纲要，
而且多数是"结论口号"而非"判定标准"——例如 java.md 原第 9 条「事务边界由业务一致性决定」
无法据以判断对错，Agent 和 reviewer 都用不上。补的方向统一是：**能判定的才写**。

- `rules/java.md` 补 8 条（11-18）：依赖方向单向；`@Transactional` 只在 Service 层、
  事务内禁调 HTTP/RPC/MQ（长事务持锁、打空连接池）；查询 `readOnly=true`；
  自调用/private 方法上事务注解静默失效；禁 `new Thread` / `Executors.newXxx`；
  禁 `static SimpleDateFormat`；异常日志必须带堆栈、禁 catch 后 return null；
  集合返回空集合不返回 null。
- `rules/security.md` 补 6 条（7-12）：**数据归属校验**（只校验"已登录"就是越权，
  最常见也最易漏）、SSRF 白名单、禁反序列化不可信数据、上传限类型大小并隔离路径、
  响应体脱敏、CORS 不与 credentials 同开。
- `rules/python.md` 补 5 条（10-14）：依赖锁精确版本 + 虚拟环境、`async def` 内禁同步阻塞
  （`requests`/`time.sleep` 会卡死事件循环）、资源用 `with`、环境变量集中读取、
  公开函数必须有类型注解。
- `rules/vue.md` 补 5 条（9-13）：组件不直连 axios（统一请求层）、props 超 5 个考虑拆分、
  **请求竞态**（快速切筛选时旧响应覆盖新数据）、路由懒加载与长列表虚拟滚动、
  权限不硬编码在模板里。
- `rules/sqlserver.md` 补 3 条：分页必须带确定性 `ORDER BY`、索引列上禁套函数或隐式转换、
  大表建索引评估 `ONLINE`。
- `checks/catalog.tsv` 新增 3 条可机器判定的（其余属人工判定，进 `skills/code-review`
  语义审查，不进机器门禁——硬塞进去必然误报）：`java-new-thread`（warning）、
  `java-static-simpledateformat`（error）、`java-catch-return-null`（warning，仅单行 catch）。
- **注意**：新增检查项属行为收紧，已有项目升级后可能出现新的 FAIL，属预期。
  升级方式：`agency update` + `agency check --install <项目>`。

## v1.8.0（2026-10-30）

**Code Review 闭环：会话内拦截 + 评审流程 + 9 条检查项（MINOR）**

问题：`agency check` 只挂在 git hook 和 CI 上，拦得住"提交"，拦不住"AI 说做完了其实没过门禁"；
`AGENTS.md` §3 第 9 步仍是"必要时进行 Code Review"，等于不做也没错；`artifacts/templates/code-review.md`
是 8 个空标题，没有判定标准；`audit` 完全不校验 review 是否真的做过。

- 新增 Cursor `stop` hook（`templates/cursor-hooks/`，由 `agency check --install` 一并写入）：
  Agent 想结束一轮时跑增量门禁，有 FAIL 就通过 `followup_message` 把它拽回来继续修。
  带三重防打扰——只在有未提交改动时跑、只在 `result=FAIL` 时介入、`loop_limit=2` 防循环。
  已存在的 `.cursor/hooks.json` 不覆盖，提示手工合并。
- 新增 `skills/code-review`：机器门禁先行 + 语义审查补充。**门禁 FAIL 时直接停**，
  不做语义审查——机器能抓的都没过，往下审会稀释重点。
- 重写 `artifacts/templates/code-review.md`：机器门禁结果、检查清单、Findings、误报申诉、
  语义审查、Decision 四选一（原为 8 个空标题）。
- `agents/quality/code-reviewer.md`：必读加 `checks/catalog.tsv` 与报告模板；工作方法第 0 步
  改为跑 `agency check`；硬约束加"门禁 FAIL 不得 APPROVE"。
- `AGENTS.md` §3 第 9 步：「必要时进行 Code Review」→「运行 `agency check`，`result=PASS`
  才能收尾；L2 至少一次 Code Review，L3 必须 Code Review + Security Review」；
  §7 汇报格式新增「机器检查」「Code Review」两行。
- `templates/task-report.md`：新增 `## Code Review` 小节（命令 / 结果 / Decision / 报告）。
- `scripts/audit.sh` 新增第 7 项：L2/L3 缺 review 记录报 FAIL、结果未显示 `result=PASS` 报 FAIL、
  `Decision=REQUEST_CHANGES` 报 FAIL、报告文件不存在报 FAIL；L1 缺失仅告警。
- `checks/catalog.tsv` 新增 12 条检查项，`run_engine` 补对应引擎：
  `java-empty-catch`（on）、`java-sql-concat`（on）、`java-createstatement`（on）、
  `sql-no-where`（on，仅单行语句）、`sql-dynamic-concat`（on）、`vue-purple-gradient`（on）、
  `py-bare-except`（on）、`py-mutable-default`（on）、`py-eval-exec`（on）、
  `java-magic-number`（off）、`vue-options-api`（off）、`vue-any`（off）。
  默认关闭的三条误报面较宽（边界值、混用写法、类型桥接），由项目在 `agency-check.conf` 打开。
  Python 三条原先完全缺失——改 `.py` 文件时门禁会 `result=PASS hits=0`，属于"假绿"；
  `py-eval-exec` 已排除 `.eval()` 方法调用，避免 PyTorch 的 `model.eval()` 误报。
- 修复 `scripts/route.sh` 摘要抽取夹带全文：`extract_summary` 原用 `$0 == "## 摘要（注入用）"`
  精确比较，而本机 BSD awk 对含多字节字符的字符串会误判相等——`## 全文` 也能命中，
  命中后 `next` 又短路掉下面的 `exit`，于是每个规则的摘要段之后把全文一并注入，
  注入体积近乎翻倍（`rules/global.md` 从 5 行变 14 行）。改用 `/^## 摘要/` 正则前缀匹配。
- 修复 `scripts/check.sh` 两处缺陷：
  - **性能**：`trim()` 原来每次 fork 一个 `sed`，在「每行 × 每检查项 × 每 glob」热路径上
    被调几十万次；改为纯 bash 参数展开后，一次暂存区检查从 >60s 降到 0.2s。
  - **空仓库**：还没有任何 commit 时 `git diff HEAD` 失败（退出 128），首次提交前检查直接挂掉；
    改为先探测 `HEAD` 是否存在，无 HEAD 时只扫未跟踪文件。
- 接入范围修正（原 `agency init` 只落地 2 个技能，其余 7 个装了 Agency 也用不到）：
  - `agency route --install` 改为安装 `skills/` 下**全部**技能，不再硬编码 `agency-route` + `git-commit`。
    尤其 `agency-task` 不落地时，L2/L3 的 `audit` 会因缺任务单直接 FAIL。
  - `agency init` 新增 `--with-gate`：一条命令装全（软链 + AGENTS.md + 全部技能 + 门禁）。
    默认仍不装门禁——它会 `git config core.hooksPath` 并写入 CI，属于改变提交行为的强制项，
    不该在用户"只想接个规范"时静默生效。
  - `scripts/doctor.sh` 改为核对技能数量（原只检查 `agency-route` 一个，且把 `skills/README.md`
    也数成技能），并新增 Cursor hook 检查。
  - 修复 `agency init` 首次接入技术栈永远检测成全量：init 原先先复制
    `templates/project-AGENTS.md` 再跑 `route --install`，而 `detect_stack` 会读 AGENTS.md 兜底，
    模板里罗列了全部技术栈示例（连"检测技术栈：java,vue,react,python,sqlserver,ai,healthcare,any"
    这行都在），于是每个新项目都被判定为全栈，摘要失去裁剪意义。改为交给 `route --install`
    自己创建 AGENTS.md，检测只依据真实文件特征（`pom.xml` / `*.vue` / `*.sql` 等）。
- 文档：`adapters/README.md` 新增「分层：哪些平台通用，哪些平台专属」与「各平台怎么用」两张表，
  明确 `agency check` + git hook + CI **与平台无关**，Cursor stop hook 只是减少提交往返的增益；
  README 安装步骤去掉重复的 `agency init`，补 `--with-gate` 与 `agency status` 自查。
- 升级方式：`agency update` 后重跑 `agency check --install <项目>` 以获取 Cursor stop hook
  （已有 `.cursor/hooks.json` 的项目需手工合并 stop 段）；重跑 `agency route --install <项目>`
  可补齐全部技能。**注意**：`audit` 新增 FAIL 项属行为收紧，
  历史 L2/L3 任务单可能出现新的 FAIL，属预期，需补 review 记录。

## v1.7.0（2026-09-20）

**Git 规范：约定式提交 + 默认 GitHub Flow（MINOR）**

- 新增 `rules/git.md`：Conventional Commits、分支命名、禁直推受保护主干、注释 SemVer tag。
- 中央不强制 Git Flow / Husky / Commitlint / 工单号；未声明时默认 GitHub Flow，项目可在 `AGENTS.md` 覆盖。
- 新增技能 `git-commit`（提交/分支/PR 时加载）；`agency route --install` 写入 `.agents/skills/git-commit`。
- 新增 `templates/githooks/commit-msg`；`agency check --install` 一并写入 `.githooks/commit-msg`。
- 总控 §6 增加提交/分支红线；路由表 `keyword|git`（`stack=any`，所有项目都注入摘要）。
## v1.6.0（2026-09-03）

**增量规范门禁：只卡 diff，不卡存量（MINOR）**

- 新增 `agency check`：按 `checks/catalog.tsv` 扫描 **git diff 新增行**。默认只开 `java-map-object` / `sql-select-star` / `secret-hardcoded`。
- `--staged` 给 pre-commit，`--base` 给 CI，`--all` 只做存量台账。
- `--install` 写入可提交的 `.agency-check/`、`.githooks/pre-commit`、`.github/workflows/agency-check.yml`、`agency-check.conf`；**不绑进** `agency init`。
- **破坏性别名**：`agency check` 不再等于 `agency status`/`doctor`。接入体检请用 `agency status` 或 `agency doctor`。
- 不做机检：魔法值、DTO 语义、医疗口径；Javert 专有规则不进中央默认 on。
- 技能 `agency-check`；契约 `contracts/check-contract.md`。

## v1.5.2（2026-09-03）

**路由回执：让「有没有触发」看得见（PATCH）**

- 写代码回复第一行必须是 `agency-route: matched=... risk=... rules=... source=...`。
- `agency route` CLI 输出同样一行；任务单增加「规范路由回执」；`agency audit` 缺回执则 WARN。
- 手册新增「怎么知道规范有没有被用到」：区分进上下文 / 模型声称匹配 / 代码是否守规。探测口令：`只做路由探测，不要改代码`。

## v1.5.1（2026-09-03）

**按规则清单落地红线 / 条件加载 / 下沉（PATCH）**

- 用户确认 `docs/规则清单.md` 建议列可直接用。
- 常驻红线收束到 global / minimalism / security 摘要 + 总控 §8 条；Map、魔法值、Java 版本、Pinia、Ant Design、医疗口径改为条件加载或下沉项目。
- 删除 Vue「蓝紫渐变」；Java 23 改为以项目为准；Spring Boot 示例前缀 `javert` → `app`。
- 性能优化拆到 `rules/performance.md` 条件加载；安全分级不再塞进写代码常驻摘要。
- 全部开发角色必读改为项目 `AGENTS.md`，不再指向中央 `context/`。
- B8 与最终汇报并存：未要求讲解时简短，规范汇报仍须完整。

## v1.5.0（2026-09-03）

**规范自动路由：提示词触发，注入规则摘要（MINOR）**

- 新增 `routes/table.tsv`：任务/文件 → Agent / Rule / Workflow 的单一真相。
- 各业务规则增加 `## 摘要（注入用）`；默认往上下文塞摘要而不是全文。
- 新增 `agency route`：可选检查器；`--install` 把路由段写入业务仓库（`AGENTS.md` / `.cursor/rules/agency-router.mdc` / `.agents/skills/agency-route`，可提交）；`--refresh-docs` 刷新本仓库文档。
- 新增技能 `agency-route`：写代码任务按 description 自动匹配，不要求用户先跑 CLI。
- `agency init` 接入项目时自动 `--install` 路由。
- 新增 `docs/规则清单.md`：摊开现行条文供圈选留/删。
- 新增 `adapters/cursor.md`。`rules/java.md` 去掉写死的 `JavertConstants`，改为以项目 `AGENTS.md` 为准。
- 总控升级 v1.5.0。

## v1.4.1（2026-08-31）

**修复项目接入软链接指向错误（PATCH）**

- 修复 `scripts/init-project.sh`：软链接建在项目 `.ai/` 目录内，相对路径需从 `.ai/` 起算，原 `REL="../$(basename ...)"` 少一层，导致所有已接入项目的 `.ai/agency` 都是死链（`doctor` 报 `FAIL=5`，但 `agency list` / `agency use` 走 CLI 自身 `AGENCY_ROOT` 仍正常，问题被长期掩盖）。
- 路径改为按项目实际深度计算，`RECURSIVE=1` 下嵌套项目同样正确；纯参数展开实现，不依赖 here-string 临时文件，兼容 bash 3.2。
- 同步修正 `README.md`、`docs/批量初始化说明.md`、`docs/日常使用手册.md` 中 6 处错误路径示例。
- 升级方式：`./scripts/init-all.sh ~/workspace` 重跑一次即可自愈全部项目（脚本已有链接比对与重建逻辑）。

## v1.4.0（2026-08-28）

**最小化决策阶梯与场景技能层（MINOR）**

- 新增 `rules/minimalism.md`：7 级最小化决策阶梯 + "先理解再最小" + bug 修根因 + 绝不偷懒清单 + 非平凡逻辑留可运行检查 + 简化留痕（提案 `20260828-ponytail-minimalism`）。
- `rules/global.md` 新增第 9 条：有意的简化必须 `agency: <上限>, <升级路径>` 注释标注。
- 新增 `scripts/debt.sh` + `agency debt`：收割 `agency:` 注释为债务台账，无升级路径标记 `no-trigger`。
- 新增 `skills/` 场景技能层：定义文档 + 3 个示例技能（debt / task-audit / diff-review）（提案 `20260828-skills`）。
- 总控 `AGENTS.md` 补"角色与技能纪律"；升级 v1.4.0。

## v1.3.1（2026-08-28）

**工具链增强（PATCH）**

- 新增 `templates/requirement.md` + `agency require`：需求单，提需求标准化（5 要素）。
- 新增 `templates/task-report.md` + `agency task`：任务单，记录 AI 实际读取/修改文件、验证命令、规则反馈。
- 新增 `agency audit`：交叉核对任务单——引用存在性、git/修改时间痕迹、规则可解析、反馈合法性；让"是否真实按规范执行"可机器核查。
- 手册新增"步骤 0 提需求"与"步骤 10 留证据/审计"。

## v1.3.0（2026-08-28）

**自进化机制上线（Evolution Layer）**

- 新增 `rules/evolution.md`：规范自进化治理规则（反馈/提案/评审/合并/版本语义/守门）。
- 新增 `agents/leadership/agency-curator.md`：规范评审官角色。
- 新增 `workflows/evolution-review.md`：评审流程。
- 新增 `evolution/`：feedback / proposals / archive / metrics 四目录。
- 新增 CLI `scripts/agency.sh`（`agency` 命令）与 `feedback.sh` / `propose.sh` / `review.sh` / `validate.sh`。
- 新增 `docs/日常使用手册.md`、`templates/proposal.md`、`CHANGELOG.md`、CI `validate.yml`。
- 总控 `AGENTS.md` 升级 v1.3：四层模型 → 五层（Agent / Rule / Workflow / Context / Evolution），新增硬规则"任务完成后必须记录规则反馈"，新增 agency-curator 路由。
- 修复：全部 Agent"开始工作前必须读取"清单编号跳号（5→8）与文件项/非文件项混排，共修正 17 个文件（提案 `20260828-修正-agent-必读清单编号与解析规则`，已归档）。
- 首条反馈与首个提案闭环完成（feedback/2026-08-28.md → archive/）。
