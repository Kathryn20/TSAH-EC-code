# 当前代码如何运行

> **历史快照（2026-10-28）。** 以下保留原执行机制、参数和当时状态。当前使用见 [用户入口](../../user/README.md)和 [Aim 2 英文 user manual](AIM2_PACKAGE_USER_MANUAL_EN.md)。

更新日期：2026-10-28，适用于目录整理后的代码。本文说明执行机制；本次同步没有运行 R、测试、患者生成、bootstrap 或 simulation。既有检查结果和 audit 按其原始日期及来源保留。

## 1. 工作目录与入口

在项目根目录运行，而不是在某个 `R/` 子目录运行。当前 Mac 使用 `/opt/homebrew/bin/Rscript`。R session 中可先设置：

```r
setwd("/Users/yixinkang/Documents/ChatGPT/Dissertation aim 2")
source("R/load_design.R")
reference <- design_reference_parameters()
stage1_gate(41L, reference$n_S, reference$r_L, reference$r_U)
```

以上仅加载设计定义、读取参考设置并作确定性 gate 查询，不生成患者。`design_reference_parameters()` 返回工作参考设置，不选择 eta、theta_U 或 M，也不返回已校准设计。PoP/PreP 可使用 base R；完整 Stage 2 还依赖 `brglm2`、`detectseparation`、`jsonlite`，缺失时按现有安装脚本处理，本次未安装或更新依赖。

| 要做什么 | 入口 | 加载后的主要能力 |
|---|---|---|
| 看 D1–D6 规则 | `R/load_design.R` | gate、PoP/PreP、mapping、EC planning、招募/lock、ATE 分析；不加载 DGP/controller |
| 复用完整 trial 与重复引擎 | `R/load_trial_runtime.R` | DGP、完整 trial、重复/汇总、audit/replay；不加载 debug builder 或 pilot controller |
| 运行原单条 debug 示例 | `R/load_simulation.R` | 保留原接口和明确 test-only 的 debug 输入 builder |
| 运行历史小规模 workflow/pilot | 对应 `load_*_debug.R`、`load_*_pilot.R`、`load_simulation_pilots.R` | 显式取得 `development/` 下的实验或调试工具 |
| 查看正式 calibration 能力 | `R/load_calibration.R` | 完整候选准备、hybrid 执行、证据 producer/adapter/选择接口；加载不等于 readiness |
| 查看正式 independent validation 能力 | `R/load_validation.R` | readiness、冻结规则交接、独立 plan/执行及分类；不加载候选搜索 controller |

这些 loader 只导入定义并配置已有本地库路径，不启动 trial。调用下面的生成、预测、执行或 replay 函数才会消耗相应数值计算预算。主实现定位见[当前函数索引](../code_review/CURRENT_FUNCTION_INDEX_ZH.md)；目录职责见[代码导航](../CODE_LAYOUT_GUIDE_ZH.md)。

## 2. 单条 trial 如何串联设计

`simulate_complete_trial()` 接收四类分开的输入：

| 输入 | 作用 |
|---|---|
| `target_rule` | 预先构建并完整锁定的 continuation `M(x)` mapping，包括 `M=0`；完整性锁不等于已校准资格 |
| `design_spec` | planning 配置、稿件来源、kappa、rho_min、alpha_star、xi、Source PS 和 CC cap 等规则 |
| `scenario_spec` | 基线/历史来源分布和固定结局 truth；由 DGP 使用，不作为分析时的已知 truth |
| `run_spec` | seed、B、B_boot、mode 与明确调试资格；重复引擎还绑定 task/source/runtime |

执行顺序是：验证输入 → 生成同一批 Stage 1 X/Y → 从实际 Y 计算 x → gate → continuation 时查询冻结的 M(x) → M>0 时执行 EC planning → 招募/checkpoint → outcome-blind reassessment、EC lock 与 CC top-up → Stage 2 结局 → 最终 ATE/推断。

Futility、early positive 和 continuation-M0 都是有效路径，不补跑到 Stage 2。Stage 1 X 供 EC planning 使用，Stage 1 Y 不进入最终 Stage 2 ATE。最终分析使用完整 Stage 2 E/CC 与锁定 EC，保留 whole-analysis CC-only fallback；数据/软件错误保存现场并停止，不能当作一次普通统计不拒绝。

返回对象包含 `record`、原输入、实际分量流、生成数据、gate/target、planning、implementation、outcomes、analysis、audit 和 timings。`record` 是普通结果 list，尚不是首批计划中的正式 `TrialRecord` class。`write_complete_trial_audit()` 在写完成包前，从实际 Y 和冻结 mapping 复核 gate、M、人数和决策 flags。

## 3. 小规模运行、重复与续跑

以下是供之后明确选择的小规模入口说明，本文没有执行这些命令。若只想验证一条原有 debug 工作流，可以使用**尚不存在**的输出目录：

```sh
cd "/Users/yixinkang/Documents/ChatGPT/Dissertation aim 2"
/opt/homebrew/bin/Rscript examples/single_complete_trial.R results/complete_trial_debug/NEW_REVIEW_RUN
```

这会实际执行一条历史预定 H1 debug 示例：默认 seed=20261026、B=50、B_boot=100，使用 test-only 的单候选 mapping。其 nS=68、候选 M=140；观察到的 x 和 gate 由数据决定。它不是完整正式候选搜索，不用来选择 winner。再次使用该 seed 是同一调试输入的重复执行，不能计作新独立 Monte Carlo 证据。不要覆盖旧目录，也不要为了得到期望分支换 seed。

批量执行时，先通过 `prepare_trial_batch()` 固定 target rule、design/scenarios、profiles（R/B/B_boot）、master seed、完整任务表及来源；再由 `run_trial_batch()` 按固定任务运行。这里“checkpoint/resume”指每条 trial 的磁盘恢复记录，与 Stage 2 招募中的 outcome-blind checkpoint 是两件不同的事。

每个 batch 保存 `batch_spec.rds/json`、`rng_schedule.csv`、`checkpoint.rds`、任务记录、timings、错误现场及预先指定的完整 audit。`resume=TRUE` 要求同一 sealed batch、环境与来源；已完成 checkpoint 校验通过后跳过，未完成/失败任务保留原 attempts 和现场。汇总保留所有 requested tasks，不把失败或未开始任务从分母中悄悄删除。

当前重复框架使用 11 个命名 L'Ecuyer-CMRG 分量流；规划、招募、结局和 bootstrap 分量分别记录。同 seed 这个标签本身不证明配对：应核对实际 component states、输入行和 bootstrap indices。不同数值预算或实验分支不能被随意当作独立 trial。

## 4. Replay、来源与历史 audit

`replay_complete_trial()` 会实际重执行一次保存的随机 debug trial。它使用原有 11 个 states；active 路径用保存的历史基线及 2M 候选行重建 reservoir，不靠 descriptive seed 重新猜测原始数据。它拒绝 fixture、正式 artifact 和已知来源漂移，不提供公开绕过开关。正式 audit 即使保存为 debug-shaped kernel 视图，仍会根据 production 来源／正式 batch phase 在 source 检查和 dispatch 前被拒绝；普通历史 debug 及明确的非正式 handoff-debug 不受影响。旧包未记录执行指纹时标为 `unbound_legacy_execution_source`，不会补写成当前版本。

`R/source_manifest.R` 为新任务显式列出各工作流的源文件。目录迁移改变了路径/来源指纹；旧冻结 batch 和第十二批 preflight 不能在当前目录上静默续跑。应使用对应旧 checkout/源码快照；不得改 checksum 或重新盖章旧包来恢复。原始 audit 和来源标识不因 GitHub 上传而改变。

完整小样本修复与运行记录见[小样本报告](../SMALL_TRIAL_VERIFICATION_20261028_ZH.md)，其完整运输包及 payload 哈希位于 `results/small_trial_delivery/20261028_run01/`。小样本的原始 `results/small_trial_verification/` 与 `results/small_trial_verification_meta/` 共 564 个文件完整保存在该包中；fresh clone 不能假定这些原始路径已展开。按包内 README 先核对 archive/member 哈希，再解到新的临时目录只读检查，不覆盖项目历史目录。目录迁移的检查与快照见[迁移报告](../CODE_LAYOUT_MIGRATION_20261028_ZH.md)及 `results/code_layout_migration/20261028_layout01/`。解包不运行 R，也不赋予旧计划在新目录续跑的资格。

## 5. 当前可以怎样解读正式接口

主方法保留 working Source PS + original Normal；Bayesian bootstrap 为敏感性分析，empirical 为基准。正式 calibration 的冻结预算是每候选每参考情景 R=2000、B=B_boot=1000。预算存在不代表当前已具备正式开跑资格。

正式链条是候选准备/完整 hybrid 评价 → `make_calibration_evidence()` → `adapt_calibration_evidence()` 重算并核验 → `freeze_calibration_winner()` → 独立 validation plan/readiness → 新随机流与新数据。当前真实 winner 仍为 NULL；debug fixture、reference 排名第一或手工 asserted winner 不能接替它。

正式资格适配 P1 已在2026-10-28单独修复：production context 与外层 design 的资格必须一致，适配层仅向严格 debug kernel 传入 `test_only=TRUE` 的局部设计副本；外层正式配置不变，结果和 audit 分别保存两套配置与签名。batch 准备、kernel 调用和 audit 投影均已补齐；debug validator 仍拒绝直接传入非 test-only 配置。局部验证使用真实 validator／dispatcher／writer 和 mock kernel，不能替代正式预算下的执行证据。详见[P1 修复记录](../PRODUCTION_P1_FIX_20261028_ZH.md)。

正式资源前置条件仍未解决；代码来源变化后须重新建立明确版本的 preflight，不能重新盖章旧计划。尤其 `prepare_hybrid_calibration()` 会预先生成 reservoirs，不能把调用它当成无数据 dry run。当前文档不提供正式启动命令，本次未运行正式 calibration 或 validation。正式 validation 必须有有效正式 winner、完整证据、冻结 bundle 和显式独立计划，无有效交接时在随机流/患者生成前停止。

既有局部测试、两条历史回归、有限 workflow 成功分别只支持其已检查的工程路径；它们不等于正式 calibration、independent validation、Type I error/power 或所有代码准确性的证明。
