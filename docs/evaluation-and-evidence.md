# Evaluation 与任务证据

## 1. 能力边界

本版引入三层可运行能力：

1. **策略核对**：`policies/agent-capabilities.tsv` 声明 Cursor 子 Agent 权限，`agency validate` 检查它是否与 frontmatter 一致。
2. **确定性 Evaluation**：`agency evaluate --strict` 对固定路由样例执行真实 CLI，验证预期命中 ID、风险等级与规则。Agent 权限声明由 `agent-policy-check.sh` 单独检查，并由 `agency validate` 将策略检查、路由 Evaluation 和 Evidence 自测整合进 CI。
3. **任务 Evidence**：`agency evidence record` 把完成状态、Agent 参与情况、人工介入、验证、Review 和已知耗时 / 成本记入项目本地证据文件；`agency evidence report` 输出聚合指标。

这不是 LLM 生成质量基准。当前不调用模型、不重放历史 Prompt、不自动评价生成代码的正确性，也不读取 Cursor / DSH 的 Token 和账单。Evaluation 测的是 Agency 自己可确定的控制面行为；Evidence 是人工自报的项目执行指标。不要把它们解释为端到端模型质量分数。

## 2. 运行 Evaluation

```bash
agency evaluate
agency evaluate --strict
```

用例位于 `evaluations/route-cases.tsv`，每条记录指定任务、文件、技术栈、必须命中的路由 ID、期望风险等级和至少一条目标规则。脚本调用真实 `scripts/route.sh`，不是对代码做字符串模拟。

`agency validate` 会将 `agent-policy-check.sh`、`evaluate.sh --strict` 和 Evidence 自测纳入规范库 CI。新增路由时应同步增加正例；涉及不应命中的规则时，可在后续版本添加负例断言。

当前指标：
- Route case pass / fail 与准确率；
- Agent 权限声明与 Prompt 契约是否一致（由 `agent-policy-check.sh` 检查，随 `agency validate` 运行）。

尚未覆盖：
- LLM 是否真的遵守 Prompt；
- 生成代码的正确率、缺陷逃逸率；
- 测试设计质量、Review finding 命中率；
- 多 Agent 带来的端到端耗时 / 费用因果变化。

这些更高层指标需要固定任务基准、可复现环境、运行时日志与人工标注，不应该用本版确定性脚本假装实现。

## 3. 记录任务证据

使用 `agency evidence record`，建议与 `agency task` 使用同一个任务 ID：

```bash
agency evidence record \
  --task-id 20261218-01 \
  --title "订单退款流程改造" \
  --status success \
  --risk L2 \
  --agents 2 \
  --parallel-agents 1 \
  --interventions 1 \
  --checks-total 12 \
  --checks-passed 12 \
  --review pass
```

按实际情况补充：
- `--duration-seconds`：只有真实测量了耗时时才填。
- `--cost-usd`：只有存在可信费用数据时才填；不能拿估算请求数冒充账单。
- `--agents`：参与本任务的 Agent 总数，包含主 Agent。
- `--parallel-agents`：峰值同时运行的 Agent 数，不是所有 Agent 的累计数。
- `--interventions`：任务过程中需要人工纠正、批准或补充关键决策的次数。口径要在同一项目内保持一致。
- `--checks-total` / `--checks-passed`：本任务真实执行的验证项总数与通过数。没有执行就保持 0，报告会显示暂无验证数据。
- `--review`：`pass` 仅用于已完成且通过的 Review；未审查填写 `not-run`。

当前记录保存在项目：

```text
.ai/evidence/tasks/<task-id>.tsv
```

每个任务 ID 只能写入一次。脚本使用同文件系统原子创建，拒绝覆盖同名记录；修正错误时应保留原证据，并另行记录说明，不要悄悄改写历史。

## 4. 汇总指标

```bash
agency evidence report
agency evidence report /path/to/project
```

报告包括：
- **任务成功率**：status=success 的任务数 / 总记录数。
- **验证通过率**：所有已记录验证项中 passed / total；没有验证数据时显示暂无数据。
- **Review 覆盖率 / 通过率**：已运行 Review 的任务比例，以及通过的 Review 比例。
- **多 Agent 任务比例**：Agent 总数大于 1 或峰值并行数大于 1 的任务比例。
- **人工介入率 / 次数**：有人工介入任务比例与介入总次数。
- **Agent 数、耗时与成本**：Agent 数平均值；耗时仅对已提供数据的任务求平均；成本仅汇总已提供的可信数据。

所有数据都是人工自报；它们可以辅助趋势比较，但不能单独证明质量因果。不同团队 / 项目必须使用一致口径，不能拿缺失值按 0 解释。原始 Prompt、模型输出、密钥、患者和客户敏感数据不得进入证据记录。

## 5. 下一阶段可扩展方向

当存在可验证的 Runtime 接口与权限授权后，可以增加：
- 运行时自动收集 Agent start/end、并行峰值和人工交接；
- 从 CLI / CI 自动导入测试结果与 Review 状态；
- 从实际账单或模型 Usage 接口采集 Token 与成本；
- 建立标准任务集和人工标注，测量代码正确性、缺陷逃逸率与 Review 召回率。

在没有可信数据源之前，保持人工自报并明确标注，优于制造“自动化指标”。
