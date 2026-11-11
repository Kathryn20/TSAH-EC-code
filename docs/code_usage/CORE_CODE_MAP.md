# Core function map

Start at `user/simulation_aim1.R`, `user/aim2_calibration.R` or
`user/aim2_validation.R`, then follow the functions below. Public function names
remain unchanged; scientific functions are implemented once. An existing installed package retains its own source
version until a separate build/install task.

| Task | Main functions | File |
|---|---|---|
| Current primary settings | `design_reference_parameters()` | `R/design/design_reference.R` |
| Legacy-compatible input object/contracts | `prototype_config()`, `validate_prototype_config()` | `R/design/design_config.R` |
| Stage 1 gate | `stage1_gate()` | `R/design/design_stage1.R` |
| PoP / PreP / minimum M | `posterior_superiority()`, `predictive_probability()`, `select_target_size()` | `R/design/planning_helpers.R` |
| Complete planning map | `build_target_map()`, `evaluate_target_map()` | `R/design/target_size_planning.R` |
| Mapping seal / validation / query | `build_design_target_map()`, `freeze_target_map()`, `query_target_size()` | `R/design/design_target_size.R` |
| Source PS / source odds | `fit_prototype_source()`, `prototype_source_scores()`, `source_odds_weights()` | `R/design/source_ps.R` |
| EC forecast / screening / ESS / initial CC | `plan_ec_information()` | `R/design/ec_information.R` |
| Nearest-neighbor selection | `.matching_ec_indices()` | `R/design/matching_selector.R` |
| Matching forecast | `aim1_matching_plan()` | `R/design/matching_planning.R` |
| Allocation / checkpoint / lock / top-up rules | `design_initial_allocation()`, `design_checkpoint_index()`, `reassess_lock_topup()` | `R/design/design_recruitment.R` |
| Final ATE / bootstrap / whole-analysis fallback | `analyze_locked_stage2()` | `R/design/final_analysis.R` |
| DGP truth / baselines / outcomes | `generate_prototype_data()`, `draw_prototype_outcomes()` | `R/simulation/data_generation.R` |
| Stage 1 joint X/Y / Stage 2 baseline interface | `generate_stage1_cohort()`, `make_stage2_compat_config()` | `R/simulation/simulation_data.R` |
| Support Stage 2 simulation adapter | `implement_stage2()` | `R/simulation/stage2_implementation.R` |
| Matching / planning-only simulation adapters | `aim1_implement_matching()`, `aim1_implement_planning_only()` | `R/simulation/stage2_comparators.R` |
| Aim 1 validated inputs | `aim1_validated_config()` | `R/simulation/aim1_user_runtime.R`, `R/simulation/aim1_handoff.R` |
| Aim 1 sensitivity settings | `aim1_sensitivity_settings()` | `R/simulation/aim1_sensitivity.R` |
| Aim 1 frozen plan | `prepare_aim1_plan()` | `R/simulation/aim1_plan.R` |
| Aim 1 shared packet / outcome pairing / execution | `run_aim1_replicate()` | `R/simulation/aim1_replicate.R` |
| Aim 1 scalar records | `aim1_method_record()` | `R/simulation/aim1_records.R` |
| Aim 1 Tables 3–7 | `summarize_aim1_tables()`, `export_aim1_tables()` | `R/reporting/aim1_tables.R` |
| Complete two-stage trial | `simulate_complete_trial()` | `R/simulation/simulate_complete_trial.R` |
| Qualified production simulation adapter | `simulate_production_trial()` | `R/simulation/production_runtime.R` |
| Batch / resume | `prepare_trial_batch()`, `run_trial_batch()` | `R/simulation/simulation_replicates.R` |
| Decision / enrollment summaries | `summarize_trial_records()` | `R/simulation/simulation_summary.R` |
| Candidate / reference screening | `prepare_calibration_candidates()` | `R/calibration/calibration_candidates.R` |
| Calibration inputs / prepare / run / read | `aim2_calibration_config()`, `prepare_aim2_calibration()`, `run_aim2_calibration()`, `read_aim2_calibration()` | `R/simulation/aim2_calibration_user.R` |
| Hybrid calibration | `prepare_hybrid_calibration()`, `run_hybrid_calibration()` | `R/calibration/calibration_production.R` |
| Evidence / frozen winner | `adapt_calibration_evidence()`, `freeze_calibration_winner()` | `R/calibration/calibration_handoff.R` |
| Local Validation inputs / prepare / run / read | `aim2_validation_config()`, `prepare_aim2_validation()`, `run_aim2_validation()`, `read_aim2_validation()` | `R/simulation/aim2_validation_user.R` |
| Independent validation plan / assessment | `make_independent_validation_plan()`, `.assess_independent_validation()` | `R/validation/validation_production.R` |
| Table 8 export | `export_table8()` | `R/reporting/table8_export.R` |

The source-side `*_user_runtime.R` files provide config/prepare/run adapters, not
scientific kernels. They are excluded from package imports and engine scopes.
Calibration uses the finite debug controller in `local_debug` mode and the
production evidence controller in explicit `formal_calibration` mode. Validation
receives the qualified frozen output in a separate task. Loading user entries
executes no tests or historical fixture builders.

Section 6.3 reports a two-sided 95% Wald interval using `qnorm(.975)`.
The one-sided comparative decision uses `qnorm(1-alpha_star)`. The supporting
90% Wald interval uses `qnorm(.95)`, which is the decision threshold when
`alpha_star=.05`. Historical audits and deployed copies retain their recorded
interval levels.

`prototype_config()` retains historical debug defaults for compatibility. Current
primary settings come from `design_reference_parameters()` and explicit plans;
the old constructor is not the primary study configuration.
