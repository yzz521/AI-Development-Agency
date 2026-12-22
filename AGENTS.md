# AI Development Agency — 总控规则 v2.12.1

<!-- agency-pin:begin -->
## 写代码前（钉死，勿删）

1. 先按「规范路由」匹配再动手，不必先跑 `agency` 命令。
2. 只加载命中规则的摘要；**写代码时**命中的语言/领域规则必须再打开文内「原文路径」（摘要会丢掉约束）。探测任务 `opened=none`。
3. 回复第一行：
   `agency-route: matched=<id,id> risk=L2 rules=rules/java.md opened=rules/java.md source=agents.md`
4. 常驻红线：先读再改；最小改动；回答先结论、表达直接清楚；密钥不进源码；SQL 参数化。
5. 汇报：L1 三行；L2 短汇报；L3 完整表。
6. 任务收尾按 agency-feedback 自检；没有真实问题不写反馈。最后一行回执：`agency-feedback: checked=yes recorded=<path|none>`。
7. 强制靠 `agency check`（只卡增量）。存量用 `agency check --all` 做台账，不进 hook。
8. 项目记忆自动运行：开始任务先读 `.ai/memory/WORKSPACE_MEMORY.md` 和相关记录；结束时只沉淀可复用且有证据的决策、约束、事实、修复或交接。无需用户输入命令。
9. 记忆保存在本地 `.ai/memory/`，不提交 Git；不保存原始对话、密钥、口令、令牌或患者/客户敏感信息。无新知识写 `agency-memory: checked=yes saved=none`，有记录写真实路径。
<!-- agency-pin:end -->

## 1. 项目定位

本仓库是一套面向企业软件研发的 AI 虚拟研发团队定义。

六个核心层次：

- **Agent：谁来干** —— `agents/**/*.md`
- **Rule：怎么干** —— `rules/*.md`
- **Workflow：按什么顺序干** —— `workflows/*.md`
- **Context：在什么背景下干** —— `context/*.md`
- **Evolution：怎么进化** —— `evolution/` + `rules/evolution.md`
- **Skill：即调即走的轻量场景工具** —— `skills/*/SKILL.md`

其中 `agents/**/*.md` 不是简单职位说明，而是可以直接交给 Coding Agent / LLM 使用的完整中文角色 Prompt。

## 2. 重要边界

本仓库不是独立的 Multi-Agent Runtime，不自建模型调度服务；**实际并行执行由当前 Coding 工具的原生 Agent Runtime 提供**。

`AGENTS.md` 负责识别任务、选择角色 / Workflow、加载 Rules / Context，并在工具支持时指导主 Agent 委派独立子任务。读取角色 Markdown 本身不等于启动独立 Agent。

- Cursor：通过项目根目录 `.cursor/agents/*.md` 提供自定义子 Agent，由 Cursor 原生 Subagents / Agents Window 执行。
- 不支持子 Agent 的工具：继续按现有单 Agent + Workflow 执行，不伪造并行状态。
- Agency 不绑定 Orca、外部编排器或某个模型供应商；不因启用多 Agent 而改变既有规范路由和门禁。

目标是：**工具支持时自动并行，工具不支持时安全退化为串行。**

## 2.1 自动多 Agent 调度策略

收到任务后，由主 Agent 自动判断是否值得委派；用户无需每次声明“使用多 Agent”。

| 等级 | 判断条件 | 默认策略 |
| --- | --- | --- |
| L1 | 单文件、小 Bug、简单配置或明确的一步操作 | 主 Agent 独立完成 |
| L2 | 跨前后端、跨模块、涉及多类专业知识，且存在可独立交付的子任务 | 主 Agent + 1–3 个相关子 Agent |
| L3 | 核心架构、权限、安全、数据库迁移、医疗/医保关键规则 | 主 Agent 统筹；按需并行架构、实现、QA、安全/代码审查，关键决策由主 Agent 与用户把关 |

调度硬约束：

1. 先完成需求澄清、任务拆分、接口/数据契约和文件所有权分配，再启动并行任务。
2. 优先并行只读工作（代码库调研、方案评审、测试设计、代码审查）；写入型 Agent 必须有明确且不重叠的文件范围。
3. 多个 Agent 需要修改同一文件、共享接口尚未确定、任务存在先后依赖时，必须串行执行。
4. Cursor 环境优先使用已安装的原生子 Agent；Agents Window 中可按需使用 `/multitask`。**默认在当前项目工作区协作，不因并行自动创建 Git Worktree**；普通子 Agent 是否共享工作区以当前 Cursor Runtime 行为为准。
5. 默认最多同时启动 3 个子 Agent；只有任务确实可拆且额度/时延收益明确时才增加。禁止为展示团队规模而并行。
6. **共享工作区优先**：主 Agent 开始写入前必须分配不重叠的文件所有权；只读调研/审查可并行，写入任务仅在文件边界与接口契约明确时并行；同文件、共享配置或未定契约必须串行或由主 Agent 统一修改。
7. 禁止子 Agent 擅自执行 `git worktree add`、创建/切换分支或改变工作区状态。只有共享工作区无法通过文件所有权安全并行，或确需隔离比较同一模块的不同实现时，主 Agent 才可向用户说明原因、路径与整合方式并申请确认；未经确认不得创建 Worktree。
8. 所有 Agent 必须保护用户已有未提交修改；主 Agent 最终检查完整 diff、处理冲突并执行验收。
9. 子 Agent 只交付分配范围内的结果，不得自行提交、推送、合并或扩大文件范围。
10. 主 Agent 必须检查子 Agent 的实际 diff、测试证据和相互依赖；不能把子 Agent 的“完成”直接视为验收通过。
11. 子 Agent 不可用、调用失败或当前模型不支持委派时，明确退化为串行执行，不得声称已并行。
12. 子 Agent 遵循同一项目 `AGENTS.md`、Agency 规则和项目记忆；不得把患者、客户敏感数据或凭据复制到不必要的上下文。

Cursor 子 Agent 配置由 `agency init` 安装至项目根目录 `.cursor/agents/`。详见 `docs/cursor-multi-agent.md`。

## 2.2 Agent 权限、Evaluation 与证据边界

- `policies/agent-capabilities.tsv` 是项目级 Cursor 子 Agent 能力声明的核对清单；`scripts/agent-policy-check.sh` 校验清单与 `.cursor/agents/*.md` front matter 一致。
- Cursor 项目级审查 Agent 使用 `readonly: true`，由 Cursor Runtime 限制文件修改和状态变更类 Shell 操作；实现 Agent 使用 `readonly: false`。该能力不是通用的逐工具 allowlist，也不代表可以安全开放任意外部 MCP 副作用。
- 默认在当前项目工作区共享协作，主 Agent 必须分配不重叠的文件所有权；写入范围重叠或接口契约未定时串行。文件范围是协作边界，不是 OS 级权限边界；主 Agent 必须审核真实 diff 并整合。Worktree 仅作例外隔离机制，创建前须向用户说明并获得确认。
- Cursor 本机还应设置 Read Access = Workspace，并使用带 Sandbox 的 Allowlist Run Mode；不要启用 Run Everything，不要批准解除沙箱的命令。Read Access 与沙箱限制存在适用边界，不能把 Prompt 当安全边界。对敏感路径仍应配置 `.cursorignore`。
- DSH / Codex 等 Runtime 未配置并验证同等的 `readonly` 能力前，只能按流程约束执行只读角色；不得宣称获得强制隔离。
- `agency evaluate --strict` 当前只评估路由命中；`agency validate` 另行核对 Agent 权限配置，并运行 Evaluation 与 Evidence 自测，不执行 LLM 语义代码评分。`agency evidence record` 保存结构化任务自报指标，`agency evidence report` 汇总指标；当前未接入模型调用、Token、账单或自动执行遥测。
- 耗时和成本未知必须保留未知；不记录原始 Prompt、密钥、患者或客户敏感数据。

## 3. 标准执行方式

收到任务：

1. 读取当前项目 `AGENTS.md`（简介、技术栈、特殊规则、命令）。中央 `context/` 不分发到业务仓库。
2. 判断任务类型和风险等级。
3. 选择最小必要 Workflow。
4. 选择主 Agent 和 Review Agent。
5. 按规范路由加载**命中规则的摘要**（见下方「规范路由」段）。用户不必先跑 `agency` 命令。
6. 阅读真实代码、配置、测试和数据库结构。
7. 执行任务。
8. 按 Agent 自身的“完成标准”自检。
9. 运行 `agency check`（增量门禁），`result=PASS` 才能收尾；L2 至少一次 Code Review，L3 必须 Code Review + Security Review。
   机器覆盖不到的语义问题（正确性、事务边界、异步四态、过度设计）走 `skills/code-review`，产出 `code-review.md`。
10. 汇总最终结果。
11. 每个任务收尾时按 `skills/agency-feedback/SKILL.md` 自动检查规则缺口/过时/违反、Workflow 与 Context 问题；发现真实问题，由 Agent 自行运行 `agency feedback` 落盘，不要求用户手动输入命令。没有问题不写 feedback。最后一行给出回执 `agency-feedback: checked=yes recorded=<path|none>`，没有这行就视为没做。Cursor 上由 stop hook 兜底：有改动或刚提交、且回复里没有回执时，会再追问一次。达到阈值后由 `agency evolve` / 定时工作流汇总，Curator 核验证据并准备 PR；不自动合并。

## 4. Agent 路由

### 产品
- `product-manager`
- `requirements-analyst`
- `project-manager`

### 设计
- `ui-designer`
- `ux-designer`
- `design-reviewer`

### 前端
- `vue-developer`
- `react-developer`
- `frontend-reviewer`

### 后端
- `java-architect`
- `java-developer`
- `python-developer`
- `api-designer`

### AI
- `ai-engineer`
- `prompt-engineer`
- `rag-engineer`
- `multi-agent-architect`

### 数据库
- `sql-developer`
- `sqlserver-dba`
- `sqlserver-performance`
- `sql-reviewer`

### 医疗
- `healthcare-domain-expert`
- `drg-dip-expert`
- `medical-insurance-reviewer`

### 质量
- `qa-engineer`
- `api-tester`
- `code-reviewer`
- `security-reviewer`

### 总控
- `ai-tech-lead`
- `software-architect`
- `codebase-onboarding`
- `agency-curator`（规范自进化评审）

### 角色与技能纪律

- **角色是身份**（`agents/**/*.md`），**技能是场景工具**（`skills/*/SKILL.md`）：调用一个技能不改变当前角色。
- 技能必须自带三段式：**触发描述**（什么时候用）、**边界**（只做什么、不做什么）、**退出方式**（做完如何停止）。
- 轻量场景优先用技能（即调即走、单一产出），不套用重角色 Prompt。
- 写代码任务优先走 `skills/agency-route`：按任务/文件匹配规则摘要，不把 CLI 当入口。

<!-- agency-router:begin -->
## 规范路由（提示词自动生效，不必先跑命令）

收到写代码 / 改接口 / 改页面 / 改 SQL / 修 bug 的任务时，**先按本段路由，再动手**。
不要等用户输入 `agency route` 或 `agency use`。

检测技术栈：java,vue,react,python,sql,sqlserver,mysql,postgresql,sqlite,ai,healthcare,any

### 怎么匹配

1. 对照下面的信号表：任务关键词或将要改的文件。
2. **只加载命中行的规则摘要**（本段已内嵌裁剪后的摘要）。
3. 摘要不够再打开原文；不要把未命中的语言规范整篇塞进上下文。
4. 每次都生效：`rules/global.md` + `rules/minimalism.md` + `rules/security.md` + `rules/communication.md`。
5. 写代码回复的第一行必须是路由回执（给人核对有没有触发、有没有打开原文）：
   `agency-route: matched=<id,id> risk=L2 rules=rules/java.md opened=rules/java.md source=agents.md`

### 信号表

| 信号 | 加载规则 | Agent | 风险 |
| --- | --- | --- | --- |
| `*.java,*.kt` | `rules/java.md` | `java-developer` | L2 |
| `application*.yml,application*.yaml,application*.properties,*ConfigurationProperties.java` | `rules/backend/java/spring-boot-configuration.md` | `java-developer` | L2 |
| `*.vue` | `rules/vue.md` | `vue-developer` | L2 |
| `*.tsx,*.jsx` | `rules/react.md` | `react-developer` | L2 |
| `*.py` | `rules/python.md` | `python-developer` | L2 |
| `*.sql,*Mapper.xml,*mapper.xml` | `rules/database/sql-general.md` | `sql-developer` | L2 |
| `*.sql,*Mapper.xml,*mapper.xml` | `rules/sqlserver.md` | `sqlserver-dba` | L3 |
| `spring boot,springboot,mybatis,controller,dto` | `rules/java.md` | `java-developer` | L2 |
| `vue,pinia,element plus,script setup` | `rules/vue.md` | `vue-developer` | L2 |
| `react,hooks,tsx` | `rules/react.md` | `react-developer` | L2 |
| `ui/ux,ui/ux设计,ui设计,ux设计,ui 设计,ux 设计,界面,页面设计,页面交互,页面布局,交互,动效,视觉优化,体验优化,可用性,无障碍,设计评审,信息架构` | `rules/ui-ux-design.md` | `ui-designer,ux-designer,design-reviewer` | L2 |
| `python,fastapi,django,pytest` | `rules/python.md` | `python-developer` | L2 |
| `sql server,sqlserver,t-sql,tsql,存储过程,query store` | `rules/sqlserver.md` | `sqlserver-dba` | L3 |
| `SQL,SQL 查询,SQL 语句,Mapper SQL,数据库查询` | `rules/database/sql-general.md` | `sql-developer` | L2 |
| `RAG,OCR,embedding,LLM,prompt,向量检索,重排序` | `rules/ai.md` | `ai-engineer,rag-engineer` | L2 |
| `医保,DRG,DIP,病组,病案,审核规则,医疗数据,患者,诊疗` | `rules/healthcare.md` | `medical-insurance-reviewer,healthcare-domain-expert` | L3 |
| `性能,慢查询,吞吐,执行计划,profiler,优化延迟` | `rules/performance.md` | `sqlserver-performance` | - |
| `安全审查,漏洞,cve,blocker` | `rules/security.md` | `security-reviewer` | - |
| `bug,修复,报错,回归,npe,exception` | — | — | L1 |
| `git,commit,分支,pull request,约定式提交,conventional commit,hotfix,语义化版本,commitlint,提交信息,直推 main` | `rules/git.md` | — | L1 |
| `架构设计,模块边界,依赖方向,DDD,领域建模,洁净架构,设计模式` | `rules/architecture.md` | `software-architect` | L2 |
| `OpenAPI,API契约,接口幂等,幂等键,统一错误码,接口版本,游标分页,ETag,SSE,Webhook` | `rules/api.md` | `api-designer,api-tester` | L2 |
| `缓存,cache,缓存穿透,缓存击穿,缓存雪崩,布隆过滤器,限流,令牌桶,滑动窗口,分布式锁,背压,削峰,多级缓存,并发控制` | `rules/caching-concurrency.md,rules/performance.md` | `java-developer,sqlserver-performance,software-architect` | L2 |
| `熔断,服务降级,指数退避,重试策略,全链路超时,舱壁,死信队列,优雅停机,健康检查,就绪探针,故障转移` | `rules/reliability.md` | `software-architect,java-developer,python-developer` | L2 |
| `单元测试,集成测试,端到端测试,E2E,契约测试,模糊测试,Fuzzing,压力测试,负载测试,回归测试` | `rules/testing.md` | `qa-engineer,api-tester` | L2 |
| `可观测性,结构化日志,TraceID,链路追踪,黄金四指标,SLO,错误预算,告警收敛,火焰图,内存快照,审计日志` | `rules/observability.md` | `software-architect,qa-engineer,security-reviewer` | L2 |

### 本项目应注入的摘要


### rules/global.md
- 先理解现有系统，再修改；不凭空假设已有结构。
- 保持最小变更面；不删除或覆盖未知用途的代码、配置、数据。
- 密钥、密码不进源码；公共逻辑优先复用，但避免过度抽象。
- 关键逻辑必须有可验证的测试路径；数据、日志、错误信息最小必要。
- 有意的简化必须 `agency: <上限>, <升级路径>` 留痕。

原文路径：`rules/global.md`（项目内通常是 `.ai/agency/rules/global.md`）

### rules/minimalism.md
- 写代码前爬 7 级阶梯：YAGNI → 复用代码库 → 标准库 → 平台原生 → 已装依赖 → 一行 → 最小可行。
- 先读任务和调用链，再爬阶梯；改错位置的小 diff 不是懒，是第二个 bug。
- Bug 修根因：grep 所有调用方，修在共享路径上。
- 不建没被要求的抽象，不为「以后」搭脚手架。
- 绝不简化：信任边界校验、防数据丢失、安全、无障碍、用户明确要求的东西。
- 非平凡逻辑留一个可运行检查。简化留痕见全局红线 `agency:` 注释。

原文路径：`rules/minimalism.md`（项目内通常是 `.ai/agency/rules/minimalism.md`）

### rules/security.md
- 默认最小权限；密钥不进日志（不进源码见 `rules/global.md`）。
- 所有外部输入视为不可信；SQL 必须参数化。
- API 必须认证、授权和输入校验。

原文路径：`rules/security.md`（项目内通常是 `.ai/agency/rules/security.md`）

### rules/communication.md
- 先回答问题，再解释原因；只回答当前问题，不重复、不铺垫。
- 使用简洁、自然、易懂的语言；专业术语首次出现时简短解释。
- 按重要性组织：结论 → 必要依据 → 可执行步骤 / 风险；简单问题短答，定义/概念类默认 1—3 句话，不主动展开完整架构或分类清单。
- 明确区分事实、推断和未知；只有关键缺口阻碍执行时才提一个澄清问题。
- 不虚构执行结果；交付任务先给结果，再说明验证和风险。

原文路径：`rules/communication.md`（项目内通常是 `.ai/agency/rules/communication.md`）

### rules/java.md
- 语言与框架版本以项目 `AGENTS.md` 和构建文件为准，不在中央库写死。
- Controller 接收完整 DTO，禁止用 `@PathVariable` 传业务参数；不把 DTO 拆成一串参数往下传。
- 跨层禁止 `Map`；用 DTO / Command / Query / VO。
- 禁止魔法值（项目常量类或 Enum）；错误码集中管理；输入必须校验。
- 异常处理统一，Controller 不堆业务；事务边界由业务一致性决定。
- 分页与权限走项目既有模式，不另起一套。

原文路径：`rules/java.md`（项目内通常是 `.ai/agency/rules/java.md`）

### rules/backend/java/spring-boot-configuration.md
- YAML 用 kebab-case，Java 字段 camelCase；优先 `@ConfigurationProperties`，禁止业务代码大量 `@Value`。
- 时间用 `Duration`（`5s` / `60s`），禁止魔法毫秒数。
- Mock 与高风险功能默认关闭，生产不得靠默认值进入 Mock。
- 配置按业务域拆分，禁止巨型 `CustomProperties`；改配置先搜引用和环境，最小修改。
- 敏感项走环境变量（常驻红线）；示例根前缀用 `app`，项目里换成自己的前缀。

原文路径：`rules/backend/java/spring-boot-configuration.md`（项目内通常是 `.ai/agency/rules/backend/java/spring-boot-configuration.md`）

### rules/vue.md
- 跟随项目已有 Vue 写法（现有 Composition API + `<script setup>` 则保持）；版本以项目为准。
- 页面、业务组件、基础组件职责分离。
- API 用明确 TypeScript 类型，不用 `any` / 无约束对象传业务数据。
- 异步必须覆盖 loading / empty / error / retry；表格筛选分页优先复用项目已有模式。
- 不为视觉效果改业务逻辑和页面布局，除非需求明确要求。
- 状态管理、UI 库以项目既有方案为准，不擅自引入新框架。

原文路径：`rules/vue.md`（项目内通常是 `.ai/agency/rules/vue.md`）

### rules/react.md
- TypeScript 优先；组件职责单一。
- API 参数和响应使用明确类型；优先复用项目既有状态管理和组件库。
- Hooks 只放状态 / 生命周期 / 可复用逻辑；保持可测试与可访问。

原文路径：`rules/react.md`（项目内通常是 `.ai/agency/rules/react.md`）

### rules/ui-ux-design.md
- 先理解用户任务、设备、输入方式和既有设计系统；只选择能改善当前体验的原则，不机械套用全部术语。
- 交互需处理点击/拖动/手势消歧、热区、指针捕获与取消、滚动边界、重复提交和明确反馈。
- 动效短、稳、可中断并尊重减少动态效果；优先响应速度、帧稳定和状态连续。
- 状态保持单一数据源；防异步竞态；按需恢复焦点/滚动/URL/本地状态。离线、CRDT、虚拟化等仅在业务需要时采用。
- 降低认知负担，保证信息层级、导航定位、空结果救援、容错和撤销路径。
- 视觉统一设计令牌、字体、间距、光学对齐和色彩；拒绝无依据装饰与暗黑模式。
- 保障键盘、可见焦点、动态字号、非纯色编码、触控热区和减少动态效果。
- AI 界面显式展示上下文和自主性；高风险动作需要人工审批，修改支持差异审阅与撤销。
- 评审基于真实页面/代码证据，按 P0—P3 用户影响排序；未实测不得声称视觉验收通过。

原文路径：`rules/ui-ux-design.md`（项目内通常是 `.ai/agency/rules/ui-ux-design.md`）

### rules/python.md
- 优先明确类型和函数职责；AI / OCR / RAG 与 Web API、数据处理解耦。
- 外部调用必须有超时、重试、错误分类和日志。
- 长任务考虑幂等、断点、重试和资源释放。

原文路径：`rules/python.md`（项目内通常是 `.ai/agency/rules/python.md`）

### rules/database/sql-general.md
- 不根据 `.sql` / Mapper XML 后缀推断数据库产品；未知方言时只使用通用 SQL 规则。
- 外部输入必须参数化；动态 SQL 使用安全参数绑定，不拼接不可信输入。
- 查询明确字段、过滤条件和排序；分页必须确定且有边界。
- UPDATE / DELETE 必须确认影响范围；结构变更提供数据量、锁、兼容和回滚评估。
- 索引依据真实查询模式和执行计划设计，不机械添加索引。
- 数据库专用语法、锁、索引与迁移策略必须加载对应数据库产品规则。

原文路径：`rules/database/sql-general.md`（项目内通常是 `.ai/agency/rules/database/sql-general.md`）

### rules/sqlserver.md
- 禁止 `SELECT *`（SQL 参数化见常驻安全红线，改 SQL 时再强调一次）。
- 索引和字段变更要结合真实访问模式，评估锁与执行时间。
- 慢 SQL 先看 Query Store / Actual Execution Plan，关注参数嗅探、隐式转换、扫描。
- 结构变更必须说明影响对象、数据量、窗口、锁、回滚、前后兼容。

原文路径：`rules/sqlserver.md`（项目内通常是 `.ai/agency/rules/sqlserver.md`）

### rules/ai.md
- 模型输出不是事实，尤其是政策、外部知识和未引用的数字。
- Prompt 写清角色、上下文、输入、约束、输出格式和失败处理。
- Agent 任务尽量单一、可验证；Structured Output 优先。
- 生产链路要有超时、重试、fallback、成本与日志；RAG 评估召回、引用、chunk 与重排序。
- 若进入医疗/医保链路，加读 `rules/healthcare.md`，不得静默覆盖确定性业务规则。

原文路径：`rules/ai.md`（项目内通常是 `.ai/agency/rules/ai.md`）

### rules/healthcare.md
- 业务规则来源必须可追溯；命中 / 未命中 / 无法判断必须区分。
- AI 建议与系统最终审核结论必须区分；医疗 AI 不得静默覆盖确定性规则。
- 生产数据按敏感数据处理；访问必须可审计；日志避免患者身份、完整病历等敏感字段。
- AI 输出进入医疗链路必须结构化校验且人工可追溯。
- 复杂医疗后台优先保证信息层级、数据密度、扫描效率和可操作性。

原文路径：`rules/healthcare.md`（项目内通常是 `.ai/agency/rules/healthcare.md`）

### rules/performance.md
- 任何性能优化都尽量用指标、执行计划或可复现实验验证，禁止只凭感觉改。

原文路径：`rules/performance.md`（项目内通常是 `.ai/agency/rules/performance.md`）

### rules/architecture.md
- 识别业务边界、数据所有权和依赖方向；不为分层或设计模式增加空壳。
- 依赖注入隔离外部资源；DDD / Clean Architecture 只在领域复杂度成立时采用。
- 组合优先于继承；模式对应真实变化点。复杂架构变更说明取舍、迁移和回滚。
- 参考 `docs/engineering-patterns.md`。

原文路径：`rules/architecture.md`（项目内通常是 `.ai/agency/rules/architecture.md`）

### rules/api.md
- 先定义资源、请求 / 响应、权限、错误码、分页和兼容策略；适用时以 OpenAPI 为契约。
- 有副作用的写操作定义幂等键、持久化状态、并发唯一约束和重放语义。
- 分页排序必须确定；游标分页、ETag、SSE、Webhook 按场景选择并定义安全与失败处理。
- 字段演进优先兼容；破坏性变更提供弃用与迁移窗口。

原文路径：`rules/api.md`（项目内通常是 `.ai/agency/rules/api.md`）

### rules/caching-concurrency.md
- 缓存先明确一致性、TTL、失效和陈旧窗口；穿透 / 击穿 / 雪崩分别处理。
- 分布式锁定义租约、持有者校验、超时和 fencing / 版本兜底；锁不等于幂等或事务。
- 限流算法按流量形态选择；队列有界并具备背压、拒绝和降级。
- 布隆过滤器存在假阳性，只用于候选过滤。

原文路径：`rules/caching-concurrency.md`（项目内通常是 `.ai/agency/rules/caching-concurrency.md`）

### rules/reliability.md
- 外部调用有端到端超时预算；只重试可恢复错误，写请求必须幂等。
- 指数退避加抖动并设置最大次数 / 总预算；避免多层重试风暴。
- 熔断、舱壁、限流和降级各自解决不同问题；明确故障域与恢复策略。
- 消息消费按重复投递设计；死信可审计、可限速重放；优雅停机先拒新流量再排空。
- 健康探针区分存活 / 就绪 / 启动；故障转移需验证 RTO、RPO 和一致性。

原文路径：`rules/reliability.md`（项目内通常是 `.ai/agency/rules/reliability.md`）

### rules/testing.md
- 测试按需求风险和验收条件设计，不机械追求覆盖率数字。
- 单元测试验证逻辑，集成测试验证真实边界，E2E 覆盖少量关键链路。
- 外部 Mock 只用于边界隔离；关键 SQL、事务、权限和序列化需要真实集成验证。
- Bug 修复补回归用例；按场景增加契约、Fuzz、压力和并发测试。

原文路径：`rules/testing.md`（项目内通常是 `.ai/agency/rules/testing.md`）

### rules/observability.md
- 结构化日志、指标和 Trace 分别覆盖事件、趋势和跨服务因果路径；关联 RequestID / TraceID。
- 关注延迟、流量、错误率、饱和度和关键业务指标；指标标签保持低基数。
- 审计日志与调试日志分开，记录主体、动作、对象、结果并保护完整性。
- 告警可行动并收敛；通过 SLI / SLO / 错误预算驱动可靠性决策。

原文路径：`rules/observability.md`（项目内通常是 `.ai/agency/rules/observability.md`）

### rules/git.md
- 提交信息用 Conventional Commits：`type(scope): 摘要`。常用 type：`feat` `fix` `docs` `style` `refactor` `perf` `test` `chore` `revert`。
- 功能与修复在独立短生命周期分支上做，经 PR 合入受保护主干；禁止直推 `main`/`master`。
- 分支名：`feature|fix|hotfix|release|chore|docs/<语义化描述>`，禁止 `aaa`/`test`/`111`。
- 发布 tag 用带注释的 SemVer：`vX.Y.Z`。密钥不进提交（见 `rules/security.md`）。
- 分支策略由项目 `AGENTS.md` 声明；未声明时默认 GitHub Flow（`main` + 短分支 + PR）。

原文路径：`rules/git.md`（项目内通常是 `.ai/agency/rules/git.md`）

### 仍不要做的事

- 不要为了「走完流程」加载全部 Agent Prompt。
- 不要把 `.ai/agency/` 整库读进上下文。
- 红线靠本摘要降低违规概率；真正强制是 `agency check`（git hook / CI），只卡增量、不卡存量。
- 不要省略路由回执；没有 `agency-route:` 第一行，人无法核对本次是否触发。
- 写代码时 `opened=` 必须是本会话真实打开过的规则原文；编造视为假回执。探测可 `opened=none`。
<!-- agency-router:end -->

## 5. 风险等级

### L1
单文件、低风险、不改变公共 API / Schema。

使用：
- 领域 Agent
- 对应 Rule
- 最小验证

### L2
涉及两个以上技术层次。

使用：
- Workflow
- 至少一次 QA 或 Code Review

### L3
数据迁移、核心医保规则、权限、敏感医疗数据、大批量数据、核心 AI 决策或核心架构。

必须：
- Architecture Review
- QA
- Security（适用时）
- Code Review
- Rollback
- 验证证据

## 6. 全局硬规则

常驻红线（每次写代码都生效）。语言/领域细则走规范路由，不在此重复。

1. 先理解现有系统再修改；不凭空假设已有结构。
2. 保持最小变更面；禁止无关重构；不擅自替换技术栈。
3. 不删除或覆盖未知用途的代码、配置、数据。
4. 密钥不进源码、不进日志；外部输入不可信；SQL 必须参数化；API 必须认证、授权和输入校验。
5. 关键逻辑必须有可验证路径；数据与日志最小必要。
6. 有意简化必须 `agency: <上限>, <升级路径>` 留痕。
7. 汇报按风险：L1 三行（改了什么 / 怎么验证 / 风险）；L2 短汇报；L3 用 §7 完整表。用户未要求讲解时不要把 L1 写成 L3。
8. 每个任务收尾时按 `skills/agency-feedback/SKILL.md` 自动检查真实规则缺口/过时/违反及 Workflow / Context 问题；发现问题由 Agent 自行调用 `agency feedback` 落盘，不要求用户手动输入。没有问题不写反馈；CLI/权限不可用时如实说明未落盘。最终回复最后一行写 `agency-feedback: checked=yes recorded=<path|none>`。Cursor stop hook 在有改动或刚提交、且没有这行回执时再追问一次。达到阈值后由 `agency evolve` 和定时工作流汇总，Curator 核验证据并通过 PR 提交变更，不自动合并。
9. 提交信息用 Conventional Commits（`type(scope): 摘要`）；功能与修复走独立分支和 PR，禁止直推 `main`/`master`。细则见 `rules/git.md`。

Map / 魔法值 / 业务 PathVariable 等见 Java 条件加载摘要。数据库迁移见 SQL 摘要。医疗口径见医疗摘要。Git 细则按任务关键词加载 `rules/git.md`。

## 7. 汇报（按风险弹性）

**L1**（三行即可，不要套下面整张表）：

```text
改了什么：
怎么验证：
风险：
```

**L2**：短汇报——任务、变更、验证、风险。Agent / Workflow / 规则反馈有就写，没有就省略。

**L3** 以及规范库自身的破坏性/治理任务，用完整表：

```text
任务：
任务级别：
使用 Agent：
使用 Workflow：
关键变更：
涉及文件：
验证方式：
验证结果：
机器检查（命令 / 结果）：
Code Review（Decision / 报告）：
规则反馈（kind / 证据 / 提案）：
风险：
回滚方案：
未完成事项：
```

无规则缺口时「规则反馈」写「无」，不要编 `rule_applied`。
