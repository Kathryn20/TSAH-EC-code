# 代码目录整理方案：供确认范围，尚未迁移

日期：2026-10-28。仅静态读取当前63个R文件和加载／指纹依赖；没有移动文件、运行R、修改源代码、改变统计规则或同步GitHub。

## 建议的两大分组

`R/`放论文的共用主实现：common、design、simulation、calibration、正式validation。`development/`放debug、pilots、按批次的preflight工具。`tests/`继续独立保存自动检查；`scripts/`再按run/verify分开入口；`docs/`与`results/`分别保存说明和证据。

正式independent validation属于论文主运行链，不能因为名字有validation就放入测试工具。`prototype_source/ec/analysis`是当前D3–D6共用内核，也不能按prototype字样划入debug。

## 当前文件归属建议（63/63，文件名先保留）

### R/common/

通用校验、随机流、审计基础及calibration/validation共用runtime；prototype_core混合的旧config暂明确标记。

| 当前文件 | 建议目标 |
|---|---|
| `R/production_runtime.R` | `R/common/production_runtime.R` |
| `R/prototype_core.R` | `R/common/prototype_core.R` |

### R/design/

论文D1–D6统计规则；包括PoP/PreP、Source PS、ESS、招募、lock、ATE和bootstrap。

| 当前文件 | 建议目标 |
|---|---|
| `R/design_recruitment.R` | `R/design/design_recruitment.R` |
| `R/design_reference.R` | `R/design/design_reference.R` |
| `R/design_stage1.R` | `R/design/design_stage1.R` |
| `R/design_target_size.R` | `R/design/design_target_size.R` |
| `R/planning_helpers.R` | `R/design/planning_helpers.R` |
| `R/prototype_analysis.R` | `R/design/prototype_analysis.R` |
| `R/prototype_ec.R` | `R/design/prototype_ec.R` |
| `R/prototype_source.R` | `R/design/prototype_source.R` |
| `R/target_size_planning.R` | `R/design/target_size_planning.R` |

### R/simulation/

DGP、完整trial、重复、汇总、共享reservoir及审计/回放。

| 当前文件 | 建议目标 |
|---|---|
| `R/prototype_data.R` | `R/simulation/prototype_data.R` |
| `R/simulate_complete_trial.R` | `R/simulation/simulate_complete_trial.R` |
| `R/simulation_audit.R` | `R/simulation/simulation_audit.R` |
| `R/simulation_data.R` | `R/simulation/simulation_data.R` |
| `R/simulation_replay.R` | `R/simulation/simulation_replay.R` |
| `R/simulation_replicates.R` | `R/simulation/simulation_replicates.R` |
| `R/simulation_reservoir.R` | `R/simulation/simulation_reservoir.R` |
| `R/simulation_summary.R` | `R/simulation/simulation_summary.R` |

### R/calibration/

完整候选、reference初筛、MC选择和正式证据交接。

| 当前文件 | 建议目标 |
|---|---|
| `R/calibration_candidates.R` | `R/calibration/calibration_candidates.R` |
| `R/calibration_contract.R` | `R/calibration/calibration_contract.R` |
| `R/calibration_handoff.R` | `R/calibration/calibration_handoff.R` |
| `R/calibration_production.R` | `R/calibration/calibration_production.R` |
| `R/calibration_selection.R` | `R/calibration/calibration_selection.R` |

### R/validation/

正式independent validation的freeze/readiness/plan/分类；不是unit tests。

| 当前文件 | 建议目标 |
|---|---|
| `R/validation_assessment.R` | `R/validation/validation_assessment.R` |
| `R/validation_entry.R` | `R/validation/validation_entry.R` |
| `R/validation_frozen.R` | `R/validation/validation_frozen.R` |
| `R/validation_production.R` | `R/validation/validation_production.R` |

### development/debug/

历史fixed-input入口、单候选builder、debug/fixture controller与历史workflow助手。

| 当前文件 | 建议目标 |
|---|---|
| `R/calibration_controller.R` | `development/debug/calibration_controller.R` |
| `R/calibration_debug_inputs.R` | `development/debug/calibration_debug_inputs.R` |
| `R/prototype_run.R` | `development/debug/prototype_run.R` |
| `R/simulation_debug_rule.R` | `development/debug/simulation_debug_rule.R` |
| `R/simulation_pilot.R` | `development/debug/simulation_pilot.R` |
| `R/validation_controller.R` | `development/debug/validation_controller.R` |

### development/pilots/

working/oracle、prediction/true-X与B/Bboot条件数值诊断。

| 当前文件 | 建议目标 |
|---|---|
| `R/pilot_bootstrap_precision.R` | `development/pilots/pilot_bootstrap_precision.R` |
| `R/pilot_precision11_adapters.R` | `development/pilots/pilot_precision11_adapters.R` |
| `R/pilot_precision11_controller.R` | `development/pilots/pilot_precision11_controller.R` |
| `R/pilot_precision11_metrics.R` | `development/pilots/pilot_precision11_metrics.R` |
| `R/pilot_precision_controller.R` | `development/pilots/pilot_precision_controller.R` |
| `R/pilot_precision_summary.R` | `development/pilots/pilot_precision_summary.R` |
| `R/pilot_prediction_controller.R` | `development/pilots/pilot_prediction_controller.R` |
| `R/pilot_prediction_models.R` | `development/pilots/pilot_prediction_models.R` |
| `R/pilot_prediction_summary.R` | `development/pilots/pilot_prediction_summary.R` |
| `R/pilot_source_oracle.R` | `development/pilots/pilot_source_oracle.R` |
| `R/pilot_true_x_controller.R` | `development/pilots/pilot_true_x_controller.R` |
| `R/pilot_true_x_models.R` | `development/pilots/pilot_true_x_models.R` |
| `R/pilot_true_x_summary.R` | `development/pilots/pilot_true_x_summary.R` |

### development/preflight/

当前按批次命名的无数据预检工具；不承担正式winner资格。

| 当前文件 | 建议目标 |
|---|---|
| `R/calibration_preflight12.R` | `development/preflight/calibration_preflight12.R` |
| `R/calibration_preflight12_candidates.R` | `development/preflight/calibration_preflight12_candidates.R` |
| `R/calibration_preflight12_resources.R` | `development/preflight/calibration_preflight12_resources.R` |

### R/（兼容加载入口）/

保留旧source路径与调用入口；迁移时显式重接依赖，之后另提供清晰的主流程入口。

| 当前文件 | 建议目标 |
|---|---|
| `R/load_calibration.R` | `R/load_calibration.R（保留入口）` |
| `R/load_calibration_debug.R` | `R/load_calibration_debug.R（保留入口）` |
| `R/load_calibration_preflight12.R` | `R/load_calibration_preflight12.R（保留入口）` |
| `R/load_design.R` | `R/load_design.R（保留入口）` |
| `R/load_fixed_input_prototype.R` | `R/load_fixed_input_prototype.R（保留入口）` |
| `R/load_precision11_pilot.R` | `R/load_precision11_pilot.R（保留入口）` |
| `R/load_precision_pilot.R` | `R/load_precision_pilot.R（保留入口）` |
| `R/load_prediction_pilot.R` | `R/load_prediction_pilot.R（保留入口）` |
| `R/load_simulation.R` | `R/load_simulation.R（保留入口）` |
| `R/load_simulation_pilots.R` | `R/load_simulation_pilots.R（保留入口）` |
| `R/load_true_x_pilot.R` | `R/load_true_x_pilot.R（保留入口）` |
| `R/load_validation.R` | `R/load_validation.R（保留入口）` |
| `R/load_validation_debug.R` | `R/load_validation_debug.R（保留入口）` |

## 迁移必须一并完成的工程调整

1. 建立显式的文件清单，重接loader、examples、scripts及tests中的source路径。正式入口要复用干净的共用runtime定义，避免通过debug controller获得必需函数。现有入口保持可调用，不复制第二套统计实现。
2. 改造非递归`list.files("R", ...)`和硬编码engine/critical source路径。应按用途列出完整源文件，不能移动后漏掉真实实现，或为了方便把所有development文件混进主设计。
3. 普通函数名、参数和统计函数体先不变；第一阶段不按D1–D6逐函数拆混合文件，不修其他科学方法，也不同时解决正式P1。需要拆分的混合模块另列最小范围。
4. 原封保留旧audit、源码快照、RNG登记和来源标签。路径/来源变化后的新结构建立新的版本和任务记录，不能改旧hash使旧任务静默resume。旧任务需保留对应旧checkout/执行快照。
5. 比较迁移前后同一输入、同一命名流的结果；先做加载/契约检查，再做明确标记的同样本回归，不增加独立MC任务、不搜索新mapping。目录整齐不等于统计正确。

## 当前已知状态

第2–4项修复与4fixture/10随机trial已在本地完成；第1项正式资格适配冲突及正式资源问题仍单列，目录迁移不表示这些问题已经修复。当前方案没有产生新的simulation结果。

原先代码+audit的GitHub写入仍处于等待用户明确授权状态；本次目录建议不视为对该main写入的授权，也未尝试绕过审批。
