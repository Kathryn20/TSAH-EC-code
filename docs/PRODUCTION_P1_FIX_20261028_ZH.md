# 正式 hybrid calibration：P1 资格适配修复

日期：2026-10-28。基线为 GitHub `main` 的 `01b7a34c3677e41ec1acadceca4ccdc73e951754`。本次只修复软件入口，不改稿件、统计公式、候选范围、预算、MC 条件或科学选择；没有运行正式 calibration／validation。

## 修复内容

正式 downstream design 的 `test_only=FALSE` 代表外层执行资格；共用的 `simulate_complete_trial()` 是严格 debug 内核，其输入检查拒绝 FALSE。原适配层只转换 run flags，导致 batch 准备和 kernel 调用被拒绝；即使绕过前两处，代表性 audit 写入仍会因使用外层 design 而被拒绝。

| 文件 | 本次变化 |
|---|---|
| `R/common/production_runtime.R` | 新增私有 `.production_kernel_design()`：要求外层资格与已检查的 production mode 一致，创建只把 `test_only` 改为 TRUE 的局部副本；production wrapper 调用内核时使用副本，并保留原 design、kernel design 及两个签名；新增检查后的 audit 投影 helper |
| `R/simulation/simulation_replicates.R` | batch 输入验证使用兼容副本，batch 本身保存原 design；audit writer 使用实际 kernel design，另外保存 `production_design_spec.rds` 与 `kernel_design_spec.rds` 并纳入 production artifact manifest |
| `R/calibration/calibration_production.R` | 错误、缺失或相反的外层资格在分配 RNG／reservoir 前停止 |
| `tests/test_production_kernel_adapter.R` | 新增确定性的准备、执行、audit、resume、来源漂移与负向资格测试 |
| `R/simulation/simulation_replay.R`、`tests/test_production_replay_boundary.R` | 正式 audit 的 debug-shaped kernel 投影仍按 production 来源拒绝进入 public debug replay；普通历史 debug 和明确的 handoff-debug 保持兼容 |

`validate_complete_trial_inputs()`、原 debug 入口及其资格限制保持原样。正式 context 不会自动把 debug design 提升为正式设计，非 production 路径也不使用适配副本。复制只涉及资格元数据；原 design 的 planning config、稿件来源、阈值、Source PS、招募和分析规则均保持不变。

## 实际验证

使用 `/opt/homebrew/bin/Rscript`，共 **161 项局部检查通过**：

- 新增 adapter 契约 51 项：实际 batch preparer、production wrapper、严格 validator、dispatcher 和 audit writer；内核在内存中被 mock，科学对象全部来自保存的历史 packet。
- 新增 preparer 负向检查 2 项：读取保存的完整 Batch12 preparation；错误／缺失资格产生预期错误，scheduler=0、reservoir=0、RNG 和输入文件不变。
- 既有 runtime 23 项、audit 语义 37 项、replay 契约 31 项、design 接口 5 项通过。
- 最后补查正式 audit 的 replay 边界 12 项：保留的正式来源、正式 batch phase 或不完整 production 元数据均在 source 检查及 dispatch 前被拒绝；普通历史 debug 和明确 handoff-debug 仍接受。修改后另行复跑既有 replay 的 31 项，全部通过，不将复跑重复计入161项。

新增 adapter suite 共 4 次 mock kernel 调用。实际覆盖了一个 mock 完成任务及其完整 audit、一个故意触发的软件错误，以及完成后的 resume；resume 没有再次调用 mock。错误任务保留现场、`phi_pos=NA` 和 unknown 状态，没有转成统计不拒绝。

合成 formal-shaped context 使用 `unit_test_P1` profile、R=1／B=50／B_boot=100，明确不能满足正式预算检查，也不是完整搜索或正式证据。审计目录和 `QUALIFICATION.txt` 均标明 `NOT_FORMAL_EVIDENCE`；它不产生 winner。

既有 runtime suite 的 debug preparation 生成了 2 个 baseline-only reservoirs；未生成结局或执行完整 trial。其他新增契约检查阻止随机抽样，复用保存的数据／随机状态。**本次真实完整 trial、prediction、bootstrap、正式 calibration、正式 validation 执行数均为 0。** 这不是正式 R=2000、B=B_boot=1000 的性能或统计验证。

## 使用与证据

正式和 debug 的公开入口不变，不新增公开 bypass 参数。当前执行机制及限制见[运行机制](code_usage/CURRENT_RUN_MECHANISM_ZH.md)，当前函数位置见[函数索引](code_review/CURRENT_FUNCTION_INDEX_ZH.md)。

需要重新运行这两组新增局部检查时，使用两个尚不存在的输出目录：

```sh
/opt/homebrew/bin/Rscript tests/test_production_kernel_adapter.R results/production_p1_fix/NEW_ADAPTER_TEST
/opt/homebrew/bin/Rscript tests/test_production_kernel_adapter.R results/production_p1_fix/NEW_EARLY_TEST early-preparer
```

这些命令是局部测试，不是正式启动命令；从项目根目录运行。它们要求已有历史 complete-trial 和 Batch12 RDS；fresh clone 如仅有运输文件，须先按原 restore／audit 说明恢复并核对，不通过重新 simulation 来生成测试输入。

完整修复证据在 `results/production_p1_fix/20261028_p1/`：迁移后的旧源码字节快照、patch、局部测试日志和进程状态、mock 完整 audit、故意错误现场、resume 证据、独立静态复核、来源与历史完整性清单。历史 audit 和来源标识不重新盖章。

最后12项及 replay 复查另存于 `results/production_p1_fix/20261028_p1_replay_boundary/`。第一批149项及其已发布审计保持原样；此 follow-up 不删除正式 audit 中的来源信息，也不将正式 kernel 视图重新标为普通 debug 数据。

`test_code_layout.R` 的旧 AST 比较针对冻结的纯迁移版本；本次有明确的功能修复，不把修改后的代码重新冒充该旧版本。当前版本使用本报告列明的适配／兼容检查，旧迁移证据继续原样保留。

P1 的资格适配阻断已修复。真实 winner 仍为 NULL；正式资源前置条件及新代码版本对应的 preflight 仍未完成。本次不执行正式搜索，也不把旧 preflight 静默转换成当前代码的已就绪计划。
