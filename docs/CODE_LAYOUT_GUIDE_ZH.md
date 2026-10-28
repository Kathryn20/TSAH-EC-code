# TSAH-EC：整理后的代码导航

日期：2026-10-28。本页说明目录职责和加载入口，供使用及初步审核。目录整理不改变统计方法，也不把已有 debug、planning mapping 或 preflight 结果提升为已校准设计。

本次实际改动、检查与限制见[整理交付记录](CODE_LAYOUT_MIGRATION_20261028_ZH.md)。

## 1. 先找主实现，再找检查工具

| 目录 | 负责什么 | 典型输入 → 输出 |
|---|---|---|
| `R/common/` | 通用检查、配置兼容、随机流与生产运行契约 | 明确配置、随机流、来源 → 经检查的运行上下文 |
| `R/design/` | D1–D6 设计规则；不负责生成患者 | 响应数、基线、历史资料、固定规则 → gate、M、EC 规划、招募/lock、ATE 分析 |
| `R/simulation/` | DGP、完整 trial、重复运行、汇总、audit 与 replay | scenario、冻结规则、命名随机流 → trial、任务记录和汇总 |
| `R/calibration/` | 候选 mapping、reference 初筛、MC 条件、规则选择及证据交接 | 冻结搜索范围、实际 requested records → 选择结果或明确未完成/无合格设计 |
| `R/validation/` | 正式 independent validation 的 readiness、冻结交接、运行及结果分类 | 有效正式证据、冻结 bundle、独立 plan → readiness 或独立验证结果 |
| `development/debug/` | 历史 fixed-input、fixture builder、小规模 debug controller | 明确 test-only 输入 → 流程调试结果 |
| `development/pilots/` | Source PS、prediction、true-X 和数值预算 pilot | 固定 packets/banks、实验配置 → 条件诊断 |
| `development/preflight/` | 第十二批无患者/无 bootstrap 的准备检查 | 搜索、预算、来源和资源说明 → preflight/audit |
| `tests/` | 自动化局部检查与回归测试 | 受控输入 → 检查通过或错误 |
| `scripts/run/` | 命令行运行脚本的实际实现 | 显式命令行参数 → 对应任务输出 |
| `scripts/verify/` | 有限检查脚本的实际实现 | 已保存输入或结果 → 检查证据 |
| `docs/`、`results/` | 使用/审查说明，以及按任务保存的证据 | 文档、任务记录和历史 audit |

正式 independent validation 属于论文运行链；`tests/` 才是代码测试。文件名中带 `prototype` 的 Source PS、EC 和分析函数仍是共用设计内核，保留在 `R/design/`。

## 2. 按目的选择加载入口

在项目根目录、干净 R session 中选择一个入口。`source()` 只加载定义；后续调用运行函数才可能生成数据或 bootstrap。

```r
setwd("/Users/yixinkang/Documents/ChatGPT/Dissertation aim 2")
source("R/load_design.R")       # D1–D6；不加载 DGP 或重复运行 controller
```

| 目的 | 入口 | 主要边界 |
|---|---|---|
| 审核/调用设计规则 | `R/load_design.R` | 不生成患者；不加载 debug/pilot/calibration controller |
| 调用完整 trial 和重复运行的共用引擎 | `R/load_trial_runtime.R` | 主 simulation runtime；不加载 debug fixture builder 或 pilot controller |
| 继续使用原单条 debug 示例 | `R/load_simulation.R` | 保留旧接口；额外提供原 debug input builder |
| 使用旧 workflow/runtime pilot | `R/load_simulation_pilots.R` | 显式加载 debug/pilot 助手 |
| 使用正式 calibration 能力 | `R/load_calibration.R` | 加载能力不等于当前可以正式开跑 |
| 使用正式 independent validation 能力 | `R/load_validation.R` | 仍须有效正式 winner、证据和显式预算 |
| 查看历史 fixed-input 例子 | `R/load_fixed_input_prototype.R` | 历史 nS=49、x=30、M=52 调试接口 |
| 使用实验或批次工具 | 原有 `load_*_pilot.R`、`load_*_debug.R`、`load_calibration_preflight12.R` | 必须显式 opt-in，不能静默进入正式路径 |

旧 `R/load_*.R` 路径保留。旧 `scripts/run_*.R`、`scripts/verify_*.R` 路径作为薄兼容入口保留，调用新子目录中的实现；日后阅读源码优先打开 `scripts/run/` 或 `scripts/verify/`。

`R/source_manifest.R` 管理显式文件映射及各工作流的来源清单。移动后不能继续用只扫描 `R/` 第一层的办法推断完整来源。

## 3. 审核 D1–D6 时先打开哪些文件

| 模块 | 主文件 | 目的 |
|---|---|---|
| D1 Stage 1 gate | [design_stage1.R](../R/design/design_stage1.R) | 用响应数和边界确定停止/继续路径 |
| D2 Target-size planning | [planning_helpers.R](../R/design/planning_helpers.R)、[target_size_planning.R](../R/design/target_size_planning.R)、[design_target_size.R](../R/design/design_target_size.R) | PoP/PreP、minimum-M、完整 mapping 的锁定与查询 |
| D3 EC information planning | [prototype_source.R](../R/design/prototype_source.R)、[prototype_ec.R](../R/design/prototype_ec.R) | baseline-only Source PS、预测、screening、weights/ESS 和初始 CC 目标 |
| D4 Recruitment | [design_recruitment.R](../R/design/design_recruitment.R) | 配额、分配状态、首次 simultaneous checkpoint |
| D5 Reassessment/lock/top-up | [design_recruitment.R](../R/design/design_recruitment.R)、[prototype_ec.R](../R/design/prototype_ec.R) | outcome-blind review、operational ESS、锁定成员及 capped top-up |
| D6 Final ATE | [prototype_analysis.R](../R/design/prototype_analysis.R) | Stage 2 与锁定 EC 的最终分析、bootstrap 和 whole-analysis fallback |

当前主实现的函数名与实际行号见[当前函数索引](code_review/CURRENT_FUNCTION_INDEX_ZH.md)。

随后阅读 `R/simulation/simulate_complete_trial.R` 看上述模块如何串联，再看 `simulation_replicates.R`、`simulation_summary.R` 了解重复和汇总。`simulation_runtime.R` 保存共用的纯 runtime 汇总函数，避免正式入口为获取该函数而加载 debug controller。

原[运行手册](code_usage/RUN_GUIDE_ZH.md)、[架构说明](code_review/ARCHITECTURE_REVIEW_ZH.md)及[函数目录](code_review/FUNCTION_CATALOG_ZH.md)保留其原始整理日期及科学背景。它们的旧源码路径/行号是当时快照；当前目录定位以本页和来源映射为准。

## 4. 来源、恢复和当前限制

迁移前源码保存在 `results/code_layout_migration/20261028_layout01/source_before/`。已有 `results/` 中的 audit、源码快照、来源标签及 RNG 登记保持原样。路径和文件指纹发生变化后，新结构属于新的执行来源；不得改写旧 hash 或把旧计划重新盖章后静默续跑。历史任务应在其对应旧 checkout/执行快照中恢复。

目录整理没有新增独立 Monte Carlo trial，也未搜索或选择新 mapping。主方法仍为 working Source PS + original Normal。随后单独完成的[P1 修复](PRODUCTION_P1_FIX_20261028_ZH.md)解决了正式配置与 debug kernel 的资格适配冲突；资源前置条件、更新来源的 preflight 仍须处理。正式 winner 仍未选定，不能据目录整理或局部检查通过启动正式 calibration/validation。

目录整理本地完成时尚未同步 GitHub。用户随后于2026-10-28明确授权将整理后的代码、文档和完整 audit，以及此前小样本修复同步到 `main`。本次同步清单见 `results/github_sync_20261028/reorg_and_small_trial/delivery_manifest.json`；历史 audit 中的当时同步状态保留原样。当前执行方式另见[运行机制](code_usage/CURRENT_RUN_MECHANISM_ZH.md)。
