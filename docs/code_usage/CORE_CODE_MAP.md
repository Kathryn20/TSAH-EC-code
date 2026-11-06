# Core code map

This map names files in the full maintenance repository. A minimal user
distribution includes Aim 1 source dependencies and the unchanged Aim 2 runner;
Aim 2 uses the installed package, whose retained source is available at
`system.file("source", package="tsahec")`.

The user files collect inputs and dispatch existing functions. Statistical and
operational rules remain in the modules below; no second design engine is copied
into `user/`.

| Task | Main functions | Maintained source |
|---|---|---|
| Aim 1 configuration and frozen task plan | `prepare_aim1_plan()` | `R/simulation/aim1_plan.R` |
| Aim 1 shared packet and four-method execution | `run_aim1_replicate()`, `.aim1_build_packet()` | `R/simulation/aim1_replicate.R` |
| Aim 1 matching/planning-only adapters | `aim1_matching_plan()`, `aim1_implement_matching()`, `aim1_implement_planning_only()` | `R/design/aim1_methods.R` |
| Aim 1 one-row method record | `aim1_method_record()` | `R/simulation/aim1_records.R` |
| Joint Stage 1 baseline/outcome generation | `generate_stage1_cohort()` | `R/simulation/simulation_data.R` |
| Stage 1 decision | `stage1_gate()` | `R/design/design_stage1.R` |
| PoP, PreP and minimum target | `posterior_superiority()`, `predictive_probability()`, `select_target_size()` | `R/design/planning_helpers.R` |
| Complete mapping, integrity lock and query | `build_design_target_map()`, `freeze_target_map()`, `query_target_size()` | `R/design/design_target_size.R` |
| EC prediction, ESS and CC target | `plan_ec_information()` | `R/design/prototype_ec.R` |
| Source PS, source odds and weighting | `fit_prototype_source()` and related score/weight helpers | `R/design/prototype_source.R` |
| Recruitment, checkpoint, lock/top-up | `implement_stage2()`, `reassess_lock_topup()` | `R/design/prototype_ec.R`, `R/design/design_recruitment.R` |
| Final ATE and whole-analysis fallback | `analyze_locked_stage2()` | `R/design/prototype_analysis.R` |
| Baseline/outcome DGP | `generate_prototype_data()`, `draw_prototype_outcomes()` | `R/simulation/prototype_data.R` |
| Complete two-stage trial | `simulate_complete_trial()` | `R/simulation/simulate_complete_trial.R` |
| Repetition/resume | `prepare_trial_batch()`, `run_trial_batch()` | `R/simulation/simulation_replicates.R` |
| Decision and enrollment summaries | `summarize_trial_records()` | `R/simulation/simulation_summary.R` |
| Candidate generation and reference screening | `prepare_calibration_candidates()` | `R/calibration/calibration_candidates.R` |
| Formal hybrid evidence producer | `prepare_hybrid_calibration()`, `run_hybrid_calibration()` | `R/calibration/calibration_production.R` |
| Evidence verification/frozen handoff | `adapt_calibration_evidence()`, `freeze_calibration_winner()` | `R/calibration/calibration_handoff.R`, `R/validation/validation_frozen.R` |
| Independent validation dispatch/classification | production validation entry and assessment helpers | `R/validation/validation_production.R`, `R/validation/validation_assessment.R` |
| Table 8 export | `export_table8()` | `R/reporting/table8_export.R` |

`R/load_aim1.R`, `R/load_design.R`, `R/load_trial_runtime.R`,
`R/load_calibration.R` and `R/load_validation.R` are developer loaders. Ordinary
users start with the two files in `user/`.

The installed Aim 2 runtime is staged from canonical modules with documented
package adapters. Its immutable provenance is part of each run. New repository
sources do not silently update an already installed package or a running job.
