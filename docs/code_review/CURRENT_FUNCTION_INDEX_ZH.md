# 当前主实现函数索引

更新日期：2026-10-28（含 P1 适配修复）。按 `R/common`、`R/design`、`R/simulation`、`R/calibration`、`R/validation` 中顶层函数定义静态生成。索引只提供定位，生成过程不执行 R、患者生成或模拟；修复的局部检查结果另见对应报告。

公开函数按源码名称列出；以点号开头的内部函数收在文末。这里的“公开”仅表示命名约定，不表示已经形成正式包 API。`development/` 的 debug/pilot/preflight 函数不列入本索引。loader 和 `R/source_manifest.R` 的入口职责见[代码导航](../CODE_LAYOUT_GUIDE_ZH.md)。

共 185 个函数定义：108 个非点号函数、77 个内部函数。源码链接使用本地绝对路径和当前行号；文件名链接使用仓库相对路径。

## 共用基础：`R/common/`

| 函数及当前行号 | 文件 |
|---|---|
| [make_production_component_streams():28](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/production_runtime.R:28>) | [production_runtime.R](../../R/common/production_runtime.R) |
| [simulate_production_trial():207](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/production_runtime.R:207>) | [production_runtime.R](../../R/common/production_runtime.R) |
| [prototype_config():6](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/prototype_core.R:6>) | [prototype_core.R](../../R/common/prototype_core.R) |
| [prototype_count():33](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/prototype_core.R:33>) | [prototype_core.R](../../R/common/prototype_core.R) |
| [validate_prototype_config():41](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/prototype_core.R:41>) | [prototype_core.R](../../R/common/prototype_core.R) |
| [validate_prototype_baselines():103](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/prototype_core.R:103>) | [prototype_core.R](../../R/common/prototype_core.R) |
| [require_prototype_dependencies():122](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/prototype_core.R:122>) | [prototype_core.R](../../R/common/prototype_core.R) |
| [make_prototype_streams():132](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/prototype_core.R:132>) | [prototype_core.R](../../R/common/prototype_core.R) |
| [with_prototype_rng():159](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/prototype_core.R:159>) | [prototype_core.R](../../R/common/prototype_core.R) |
| [prototype_check_rng_caller():181](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/prototype_core.R:181>) | [prototype_core.R](../../R/common/prototype_core.R) |
| [new_prototype_audit():192](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/prototype_core.R:192>) | [prototype_core.R](../../R/common/prototype_core.R) |
| [audit_event():199](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/prototype_core.R:199>) | [prototype_core.R](../../R/common/prototype_core.R) |
| [stop_prototype_numerical():209](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/prototype_core.R:209>) | [prototype_core.R](../../R/common/prototype_core.R) |
| [prototype_fault():215](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/prototype_core.R:215>) | [prototype_core.R](../../R/common/prototype_core.R) |

## D1–D6 设计规则：`R/design/`

| 函数及当前行号 | 文件 |
|---|---|
| [design_initial_allocation():37](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_recruitment.R:37>) | [design_recruitment.R](../../R/design/design_recruitment.R) |
| [design_checkpoint_index():48](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_recruitment.R:48>) | [design_recruitment.R](../../R/design/design_recruitment.R) |
| [design_recruitment_state():63](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_recruitment.R:63>) | [design_recruitment.R](../../R/design/design_recruitment.R) |
| [design_next_assignment():115](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_recruitment.R:115>) | [design_recruitment.R](../../R/design/design_recruitment.R) |
| [design_remaining_allocation():163](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_recruitment.R:163>) | [design_recruitment.R](../../R/design/design_recruitment.R) |
| [reassess_lock_topup():284](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_recruitment.R:284>) | [design_recruitment.R](../../R/design/design_recruitment.R) |
| [design_reference_parameters():7](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_reference.R:7>) | [design_reference.R](../../R/design/design_reference.R) |
| [validate_stage1_rule():7](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_stage1.R:7>) | [design_stage1.R](../../R/design/design_stage1.R) |
| [stage1_gate():29](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_stage1.R:29>) | [design_stage1.R](../../R/design/design_stage1.R) |
| [build_design_target_map():64](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_target_size.R:64>) | [design_target_size.R](../../R/design/design_target_size.R) |
| [freeze_target_map():184](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_target_size.R:184>) | [design_target_size.R](../../R/design/design_target_size.R) |
| [validate_frozen_target_map():212](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_target_size.R:212>) | [design_target_size.R](../../R/design/design_target_size.R) |
| [query_target_size():285](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_target_size.R:285>) | [design_target_size.R](../../R/design/design_target_size.R) |
| [check_count():5](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/planning_helpers.R:5>) | [planning_helpers.R](../../R/design/planning_helpers.R) |
| [check_probability():12](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/planning_helpers.R:12>) | [planning_helpers.R](../../R/design/planning_helpers.R) |
| [beta_binomial_mass():20](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/planning_helpers.R:20>) | [planning_helpers.R](../../R/design/planning_helpers.R) |
| [posterior_superiority():37](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/planning_helpers.R:37>) | [planning_helpers.R](../../R/design/planning_helpers.R) |
| [check_prior():70](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/planning_helpers.R:70>) | [planning_helpers.R](../../R/design/planning_helpers.R) |
| [predictive_probability():77](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/planning_helpers.R:77>) | [planning_helpers.R](../../R/design/planning_helpers.R) |
| [select_target_size():107](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/planning_helpers.R:107>) | [planning_helpers.R](../../R/design/planning_helpers.R) |
| [mix_prototype_ate():7](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_analysis.R:7>) | [prototype_analysis.R](../../R/design/prototype_analysis.R) |
| [prototype_empty_bootstrap():50](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_analysis.R:50>) | [prototype_analysis.R](../../R/design/prototype_analysis.R) |
| [prototype_empty_final_weights():55](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_analysis.R:55>) | [prototype_analysis.R](../../R/design/prototype_analysis.R) |
| [validate_prototype_analysis_data():61](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_analysis.R:61>) | [prototype_analysis.R](../../R/design/prototype_analysis.R) |
| [resolve_prototype_final_review():102](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_analysis.R:102>) | [prototype_analysis.R](../../R/design/prototype_analysis.R) |
| [prototype_hybrid_estimate():204](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_analysis.R:204>) | [prototype_analysis.R](../../R/design/prototype_analysis.R) |
| [bootstrap_prototype_ate():231](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_analysis.R:231>) | [prototype_analysis.R](../../R/design/prototype_analysis.R) |
| [analyze_stage2():306](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_analysis.R:306>) | [prototype_analysis.R](../../R/design/prototype_analysis.R) |
| [analyze_locked_stage2():460](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_analysis.R:460>) | [prototype_analysis.R](../../R/design/prototype_analysis.R) |
| [prototype_baseline_view():8](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_ec.R:8>) | [prototype_ec.R](../../R/design/prototype_ec.R) |
| [prototype_support_radius():16](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_ec.R:16>) | [prototype_ec.R](../../R/design/prototype_ec.R) |
| [prototype_support_indices():40](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_ec.R:40>) | [prototype_ec.R](../../R/design/prototype_ec.R) |
| [prototype_cc_requirement():58](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_ec.R:58>) | [prototype_ec.R](../../R/design/prototype_ec.R) |
| [prototype_summarize_ess():76](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_ec.R:76>) | [prototype_ec.R](../../R/design/prototype_ec.R) |
| [plan_ec_information():95](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_ec.R:95>) | [prototype_ec.R](../../R/design/prototype_ec.R) |
| [prototype_ec_review():227](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_ec.R:227>) | [prototype_ec.R](../../R/design/prototype_ec.R) |
| [implement_stage2():244](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_ec.R:244>) | [prototype_ec.R](../../R/design/prototype_ec.R) |
| [fit_prototype_source():47](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_source.R:47>) | [prototype_source.R](../../R/design/prototype_source.R) |
| [prototype_source_scores():140](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_source.R:140>) | [prototype_source.R](../../R/design/prototype_source.R) |
| [source_odds_weights():162](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_source.R:162>) | [prototype_source.R](../../R/design/prototype_source.R) |
| [prototype_balance():194](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_source.R:194>) | [prototype_source.R](../../R/design/prototype_source.R) |
| [check_stage1_bounds():5](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/target_size_planning.R:5>) | [target_size_planning.R](../../R/design/target_size_planning.R) |
| [build_target_map():12](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/target_size_planning.R:12>) | [target_size_planning.R](../../R/design/target_size_planning.R) |
| [evaluate_target_map():40](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/target_size_planning.R:40>) | [target_size_planning.R](../../R/design/target_size_planning.R) |

## 数据生成、trial、重复运行及 audit：`R/simulation/`

| 函数及当前行号 | 文件 |
|---|---|
| [prototype_trial_marginal_risk():8](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/prototype_data.R:8>) | [prototype_data.R](../../R/simulation/prototype_data.R) |
| [calibrate_prototype_truth():36](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/prototype_data.R:36>) | [prototype_data.R](../../R/simulation/prototype_data.R) |
| [generate_prototype_data():84](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/prototype_data.R:84>) | [prototype_data.R](../../R/simulation/prototype_data.R) |
| [draw_prototype_outcomes():112](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/prototype_data.R:112>) | [prototype_data.R](../../R/simulation/prototype_data.R) |
| [validate_complete_trial_inputs():7](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulate_complete_trial.R:7>) | [simulate_complete_trial.R](../../R/simulation/simulate_complete_trial.R) |
| [complete_trial_record():77](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulate_complete_trial.R:77>) | [simulate_complete_trial.R](../../R/simulation/simulate_complete_trial.R) |
| [simulate_complete_trial():154](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulate_complete_trial.R:154>) | [simulate_complete_trial.R](../../R/simulation/simulate_complete_trial.R) |
| [write_complete_trial_audit():246](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_audit.R:246>) | [simulation_audit.R](../../R/simulation/simulation_audit.R) |
| [save_complete_trial_failure():393](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_audit.R:393>) | [simulation_audit.R](../../R/simulation/simulation_audit.R) |
| [make_complete_trial_streams():60](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_data.R:60>) | [simulation_data.R](../../R/simulation/simulation_data.R) |
| [prepare_simulation_scenario():79](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_data.R:79>) | [simulation_data.R](../../R/simulation/simulation_data.R) |
| [validate_simulation_scenario():107](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_data.R:107>) | [simulation_data.R](../../R/simulation/simulation_data.R) |
| [generate_stage1_cohort():159](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_data.R:159>) | [simulation_data.R](../../R/simulation/simulation_data.R) |
| [generate_stage2_baselines():188](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_data.R:188>) | [simulation_data.R](../../R/simulation/simulation_data.R) |
| [make_stage2_compat_config():215](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_data.R:215>) | [simulation_data.R](../../R/simulation/simulation_data.R) |
| [replay_complete_trial():99](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replay.R:99>) | [simulation_replay.R](../../R/simulation/simulation_replay.R) |
| [trial_batch_source_fingerprints():15](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:15>) | [simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [make_trial_batch_streams():71](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:71>) | [simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [prepare_trial_batch():113](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:113>) | [simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [run_trial_batch():429](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:429>) | [simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [read_trial_batch():657](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:657>) | [simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [write_trial_batch_tables():670](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:670>) | [simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [make_stage2_reservoir():8](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_reservoir.R:8>) | [simulation_reservoir.R](../../R/simulation/simulation_reservoir.R) |
| [validate_stage2_reservoir():23](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_reservoir.R:23>) | [simulation_reservoir.R](../../R/simulation/simulation_reservoir.R) |
| [consume_stage2_reservoir():63](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_reservoir.R:63>) | [simulation_reservoir.R](../../R/simulation/simulation_reservoir.R) |
| [summarize_pilot_runtime():7](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_runtime.R:7>) | [simulation_runtime.R](../../R/simulation/simulation_runtime.R) |
| [summarize_trial_records():122](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_summary.R:122>) | [simulation_summary.R](../../R/simulation/simulation_summary.R) |

## 候选、选择与证据交接：`R/calibration/`

| 函数及当前行号 | 文件 |
|---|---|
| [prepare_calibration_candidates():9](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_candidates.R:9>) | [calibration_candidates.R](../../R/calibration/calibration_candidates.R) |
| [check_calibration_feasibility():65](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_contract.R:65>) | [calibration_contract.R](../../R/calibration/calibration_contract.R) |
| [exact_reference_probability():83](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_contract.R:83>) | [calibration_contract.R](../../R/calibration/calibration_contract.R) |
| [rank_reference_candidates():116](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_contract.R:116>) | [calibration_contract.R](../../R/calibration/calibration_contract.R) |
| [screen_calibration_mappings():142](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_contract.R:142>) | [calibration_contract.R](../../R/calibration/calibration_contract.R) |
| [validate_calibration_preparation():216](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_contract.R:216>) | [calibration_contract.R](../../R/calibration/calibration_contract.R) |
| [make_calibration_evidence():159](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_handoff.R:159>) | [calibration_handoff.R](../../R/calibration/calibration_handoff.R) |
| [adapt_calibration_evidence():224](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_handoff.R:224>) | [calibration_handoff.R](../../R/calibration/calibration_handoff.R) |
| [freeze_calibration_winner():267](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_handoff.R:267>) | [calibration_handoff.R](../../R/calibration/calibration_handoff.R) |
| [prepare_hybrid_calibration():6](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_production.R:6>) | [calibration_production.R](../../R/calibration/calibration_production.R) |
| [run_hybrid_calibration():122](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_production.R:122>) | [calibration_production.R](../../R/calibration/calibration_production.R) |
| [cp_program_bounds():26](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_selection.R:26>) | [calibration_selection.R](../../R/calibration/calibration_selection.R) |
| [assess_hybrid_candidates():74](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_selection.R:74>) | [calibration_selection.R](../../R/calibration/calibration_selection.R) |
| [select_hybrid_rule():158](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_selection.R:158>) | [calibration_selection.R](../../R/calibration/calibration_selection.R) |

## 正式独立验证及 readiness：`R/validation/`

| 函数及当前行号 | 文件 |
|---|---|
| [classify_validation_counts():24](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_assessment.R:24>) | [validation_assessment.R](../../R/validation/validation_assessment.R) |
| [classify_validation_records():65](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_assessment.R:65>) | [validation_assessment.R](../../R/validation/validation_assessment.R) |
| [run_independent_validation():9](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_entry.R:9>) | [validation_entry.R](../../R/validation/validation_entry.R) |
| [validation_handoff_contract():50](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_frozen.R:50>) | [validation_frozen.R](../../R/validation/validation_frozen.R) |
| [check_validation_readiness():76](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_frozen.R:76>) | [validation_frozen.R](../../R/validation/validation_frozen.R) |
| [make_validation_debug_fixture():196](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_frozen.R:196>) | [validation_frozen.R](../../R/validation/validation_frozen.R) |
| [validate_frozen_validation_bundle():259](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_frozen.R:259>) | [validation_frozen.R](../../R/validation/validation_frozen.R) |
| [make_independent_validation_plan():62](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_production.R:62>) | [validation_production.R](../../R/validation/validation_production.R) |
| [read_independent_validation():398](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_production.R:398>) | [validation_production.R](../../R/validation/validation_production.R) |

<details>
<summary>内部函数定位（以点号开头）</summary>

| 函数及当前行号 | 文件 |
|---|---|
| [.production_prior_rng_paths():6](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/production_runtime.R:6>) | [R/common/production_runtime.R](../../R/common/production_runtime.R) |
| [.production_prior_states():14](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/production_runtime.R:14>) | [R/common/production_runtime.R](../../R/common/production_runtime.R) |
| [.production_budget():71](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/production_runtime.R:71>) | [R/common/production_runtime.R](../../R/common/production_runtime.R) |
| [.production_calibration_profile():83](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/production_runtime.R:83>) | [R/common/production_runtime.R](../../R/common/production_runtime.R) |
| [.production_critical_source_paths():108](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/production_runtime.R:108>) | [R/common/production_runtime.R](../../R/common/production_runtime.R) |
| [.production_require_source_coverage():112](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/production_runtime.R:112>) | [R/common/production_runtime.R](../../R/common/production_runtime.R) |
| [.production_primary_downstream_profile():118](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/production_runtime.R:118>) | [R/common/production_runtime.R](../../R/common/production_runtime.R) |
| [.production_validate_context():134](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/production_runtime.R:134>) | [R/common/production_runtime.R](../../R/common/production_runtime.R) |
| [.production_kernel_design():165](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/production_runtime.R:165>) | [R/common/production_runtime.R](../../R/common/production_runtime.R) |
| [.production_kernel_audit_view():180](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/production_runtime.R:180>) | [R/common/production_runtime.R](../../R/common/production_runtime.R) |
| [.validate_production_calibration_search():260](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/common/production_runtime.R:260>) | [R/common/production_runtime.R](../../R/common/production_runtime.R) |
| [.validate_design_recruitment_inputs():8](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_recruitment.R:8>) | [R/design/design_recruitment.R](../../R/design/design_recruitment.R) |
| [.validate_design_assignments():25](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_recruitment.R:25>) | [R/design/design_recruitment.R](../../R/design/design_recruitment.R) |
| [.validate_design_recruitment_state():90](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_recruitment.R:90>) | [R/design/design_recruitment.R](../../R/design/design_recruitment.R) |
| [.resolve_operational_ec_review():195](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_recruitment.R:195>) | [R/design/design_recruitment.R](../../R/design/design_recruitment.R) |
| [.target_planning_config():10](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_target_size.R:10>) | [R/design/design_target_size.R](../../R/design/design_target_size.R) |
| [.validate_target_map_payload():77](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_target_size.R:77>) | [R/design/design_target_size.R](../../R/design/design_target_size.R) |
| [.target_rule_md5():159](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_target_size.R:159>) | [R/design/design_target_size.R](../../R/design/design_target_size.R) |
| [.target_rule_commit():171](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/design_target_size.R:171>) | [R/design/design_target_size.R](../../R/design/design_target_size.R) |
| [.prototype_capture_fit():4](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_source.R:4>) | [R/design/prototype_source.R](../../R/design/prototype_source.R) |
| [.prototype_fit_check():26](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/design/prototype_source.R:26>) | [R/design/prototype_source.R](../../R/design/prototype_source.R) |
| [.prototype_draw_baselines():65](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/prototype_data.R:65>) | [R/simulation/prototype_data.R](../../R/simulation/prototype_data.R) |
| [.complete_trial_stage1_fixture():52](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulate_complete_trial.R:52>) | [R/simulation/simulate_complete_trial.R](../../R/simulation/simulate_complete_trial.R) |
| [.validate_complete_trial_component_streams():138](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulate_complete_trial.R:138>) | [R/simulation/simulate_complete_trial.R](../../R/simulation/simulate_complete_trial.R) |
| [.complete_audit_canonical_path():11](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_audit.R:11>) | [R/simulation/simulation_audit.R](../../R/simulation/simulation_audit.R) |
| [.complete_audit_directory():40](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_audit.R:40>) | [R/simulation/simulation_audit.R](../../R/simulation/simulation_audit.R) |
| [.complete_audit_json_safe():78](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_audit.R:78>) | [R/simulation/simulation_audit.R](../../R/simulation/simulation_audit.R) |
| [.validate_complete_audit_result():100](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_audit.R:100>) | [R/simulation/simulation_audit.R](../../R/simulation/simulation_audit.R) |
| [.simulation_fields():6](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_data.R:6>) | [R/simulation/simulation_data.R](../../R/simulation/simulation_data.R) |
| [.simulation_count():15](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_data.R:15>) | [R/simulation/simulation_data.R](../../R/simulation/simulation_data.R) |
| [.simulation_probability():23](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_data.R:23>) | [R/simulation/simulation_data.R](../../R/simulation/simulation_data.R) |
| [.simulation_signature():31](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_data.R:31>) | [R/simulation/simulation_data.R](../../R/simulation/simulation_data.R) |
| [.simulation_streams():42](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_data.R:42>) | [R/simulation/simulation_data.R](../../R/simulation/simulation_data.R) |
| [.simulation_replay_source_check():7](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replay.R:7>) | [R/simulation/simulation_replay.R](../../R/simulation/simulation_replay.R) |
| [.simulation_replay_baselines():34](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replay.R:34>) | [R/simulation/simulation_replay.R](../../R/simulation/simulation_replay.R) |
| [.simulation_replay_dispatch():55](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replay.R:55>) | [R/simulation/simulation_replay.R](../../R/simulation/simulation_replay.R) |
| [.batch4_string():5](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:5>) | [R/simulation/simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [.batch4_environment():26](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:26>) | [R/simulation/simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [.batch4_atomic():37](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:37>) | [R/simulation/simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [.batch4_rds():45](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:45>) | [R/simulation/simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [.batch4_csv():49](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:49>) | [R/simulation/simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [.batch4_json():53](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:53>) | [R/simulation/simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [.batch4_empty_timing():59](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:59>) | [R/simulation/simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [.batch4_validate():306](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:306>) | [R/simulation/simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [.batch4_blank_records():323](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:323>) | [R/simulation/simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [.batch4_put_record():348](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:348>) | [R/simulation/simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [.batch4_time_rows():363](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:363>) | [R/simulation/simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [.batch4_runtime_evidence():371](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:371>) | [R/simulation/simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [.batch4_manifest_save():402](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:402>) | [R/simulation/simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [.batch4_validate_checkpoint():411](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_replicates.R:411>) | [R/simulation/simulation_replicates.R](../../R/simulation/simulation_replicates.R) |
| [.validate_summary_records():7](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_summary.R:7>) | [R/simulation/simulation_summary.R](../../R/simulation/simulation_summary.R) |
| [.summary_mean():99](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_summary.R:99>) | [R/simulation/simulation_summary.R](../../R/simulation/simulation_summary.R) |
| [.summary_category_counts():106](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/simulation/simulation_summary.R:106>) | [R/simulation/simulation_summary.R](../../R/simulation/simulation_summary.R) |
| [.calibration_search_config():11](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_contract.R:11>) | [R/calibration/calibration_contract.R](../../R/calibration/calibration_contract.R) |
| [.handoff_flag():4](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_handoff.R:4>) | [R/calibration/calibration_handoff.R](../../R/calibration/calibration_handoff.R) |
| [.calibration_handoff_selection_core():13](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_handoff.R:13>) | [R/calibration/calibration_handoff.R](../../R/calibration/calibration_handoff.R) |
| [.handoff_metadata():33](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_handoff.R:33>) | [R/calibration/calibration_handoff.R](../../R/calibration/calibration_handoff.R) |
| [.validate_handoff_records():46](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_handoff.R:46>) | [R/calibration/calibration_handoff.R](../../R/calibration/calibration_handoff.R) |
| [.handoff_selection():123](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_handoff.R:123>) | [R/calibration/calibration_handoff.R](../../R/calibration/calibration_handoff.R) |
| [.freeze_calibration_evidence_winner():187](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_handoff.R:187>) | [R/calibration/calibration_handoff.R](../../R/calibration/calibration_handoff.R) |
| [.calibration_handoff_collect():80](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_production.R:80>) | [R/calibration/calibration_production.R](../../R/calibration/calibration_production.R) |
| [.calibration_handoff_write():96](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_production.R:96>) | [R/calibration/calibration_production.R](../../R/calibration/calibration_production.R) |
| [.hybrid_scalar_probability():4](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_selection.R:4>) | [R/calibration/calibration_selection.R](../../R/calibration/calibration_selection.R) |
| [.hybrid_count():13](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_selection.R:13>) | [R/calibration/calibration_selection.R](../../R/calibration/calibration_selection.R) |
| [.hybrid_candidate_metadata():42](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/calibration/calibration_selection.R:42>) | [R/calibration/calibration_selection.R](../../R/calibration/calibration_selection.R) |
| [.validation_execution_flag():5](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_assessment.R:5>) | [R/validation/validation_assessment.R](../../R/validation/validation_assessment.R) |
| [.validation_count_projection():12](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_assessment.R:12>) | [R/validation/validation_assessment.R](../../R/validation/validation_assessment.R) |
| [.validation_engine_source_paths():5](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_frozen.R:5>) | [R/validation/validation_frozen.R](../../R/validation/validation_frozen.R) |
| [.validation_orchestration_source_paths():10](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_frozen.R:10>) | [R/validation/validation_frozen.R](../../R/validation/validation_frozen.R) |
| [.validation_implementation_spec():14](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_frozen.R:14>) | [R/validation/validation_frozen.R](../../R/validation/validation_frozen.R) |
| [.validate_validation_debug_design():159](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_frozen.R:159>) | [R/validation/validation_frozen.R](../../R/validation/validation_frozen.R) |
| [.validate_frozen_calibrated_bundle():7](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_production.R:7>) | [R/validation/validation_production.R](../../R/validation/validation_production.R) |
| [.production_validation_json():53](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_production.R:53>) | [R/validation/validation_production.R](../../R/validation/validation_production.R) |
| [.validate_independent_validation_plan():146](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_production.R:146>) | [R/validation/validation_production.R](../../R/validation/validation_production.R) |
| [.assess_independent_validation():286](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_production.R:286>) | [R/validation/validation_production.R](../../R/validation/validation_production.R) |
| [.independent_validation_outputs():323](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_production.R:323>) | [R/validation/validation_production.R](../../R/validation/validation_production.R) |
| [.run_validation_dispatch():349](</Users/yixinkang/Documents/ChatGPT/Dissertation aim 2/R/validation/validation_production.R:349>) | [R/validation/validation_production.R](../../R/validation/validation_production.R) |

</details>

后续源码变动可能改变行号。正式调用使用稳定 loader 和函数入口；本索引不是冻结执行来源清单，不能用于给历史 artifact 重新盖章。
