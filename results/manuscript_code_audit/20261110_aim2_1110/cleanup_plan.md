> Initial module findings and scoped fixes. Final disposition is recorded in docs/code_review/MANUSCRIPT_CODE_AUDIT_1110_ZH.md.

# Current-facing cleanup plan (read-only)

Goal: one current Aim 2 calibration front door and one validation front door; preserve historical sources, tests and server deployments. No files were edited for this plan.

## Safe current-navigation/doc cleanup now

1. **Root `README.md`**: replace Aim 2 link to `user/simulation_aim2.R` with two current links `user/aim2_calibration.R` and `user/aim2_validation.R`. Change 'two user entries' to 'user entries' where counting files. Keep Aim 1 unchanged.
2. **`R/README.md` and `user/README.md`**: remove stale 'two entries' wording; user README already routes the correct three current workflows. Keep core-function map and ownership descriptions.
3. **`docs/code_usage/AIM2_PACKAGE_USER_MANUAL_EN.md`**: make its main copyable calibration configuration use the current n70/nH300, grid101:200, eta.90:.99, theta.50/.60/.70/.80 profile. Tiny155:162/.91/.50 fixture examples belong to development/test evidence, not the primary reader workflow. Preserve explicitly labelled small numerical debugging budgets; do not imply tiny R constitutes formal qualification.
4. The manual's current-facing paragraph advertising `run_aim2_reference()` can be removed. That separate file is an old exploratory floor scan, not current fixed-grid reference shortlisting. The current Calibration entry already exports reference_summary and complete candidate_mappings.
5. **`user/simulation_aim2.R`**: remove its old n68/140:200/.93/.45 copyable example header; mark the remaining wrapper 'legacy installed-package compatibility; use aim2_calibration.R / aim2_validation.R for current source-tree work'. Preserve its functions/path for old users/tests.
6. **`docs/code_usage/CURRENT_RUN_MECHANISM_ZH.md`**: add an explicit dated historical banner and current guide links rather than rewriting the whole 20261028 snapshot. It currently calls itself current while discussing n68 single debug, old readiness and deployment state.
7. **`docs/DOCUMENTATION_START_HERE_ZH.md`**: lead with user/README and current English Aim 1/Aim 2 manuals, then core map. Its current first link sends readers to the old RUN_GUIDE_ZH snapshot.
8. **`docs/code_usage/PARAMETERS_AND_OUTPUTS_ZH.md`**, `docs/section4_review.md`, `docs/code_usage/AIM1_INTERFACES_DEBUG_ZH.md`: add dated historical/engineering-example labels or remove links from current navigation. The old RUN_GUIDE_ZH already has a correct historical banner, so further rewriting is unnecessary.

## Keep files that have real dependencies

- **Do not delete `user/aim2_reference.R`.** `R/simulation/aim1_user_runtime.R::aim1_aligned_reference_config()` sources it and reads its versioned illustration. Keep its old params and old provenance together, label it historical reference-only. Changing it to current defaults while keeping M_report_reference155 would fabricate an uncomputed current result.
- Keep `scripts/package/run_simulation_aim2.R` for now. The new local Calibration entry extracts `.aim2_local_candidates()` from it; the old installed-package wrapper also uses it. Its default reference calls must explicitly use the legacy profile when the installed namespace exposes the new profile argument, otherwise current default plus hardcoded old commit will disagree in a future package.
- Preserve `examples/single_complete_trial.R`: scripts/verify/verify_complete_trial.R binds it into verification sources.
- Preserve `examples/run_hybrid_calibration_debug.R`, `run_independent_validation_debug.R`, `run_small_workflow_pilot.R`, `run_runtime_pilot.R`: debug source inventories name them (`development/debug/calibration_debug_inputs.R`, simulation_pilot.R, scripts/run/run_batch6_debug.R). Physical moves require explicit compatibility/shim/source-list updates; avoid them in this scope.
- Old fixed_input_target_size, fixed_input_replicate and aim1_single_replicate examples can be demoted from current navigation without deleting files. They illustrate versioned engineering cases, not current manuscript inputs.
- Do not alter server scripts, .sbatch files, old frozen plan/source snapshots or result labels.

## Package boundary

The existing package scope already excludes user controllers, examples, debug/pilot/test artifacts and historical audits. Removing historical files is not required to keep them out of a future package. Update navigation and labels first; retain the explicit package inventory. Do not rebuild/install in this review.

## Independent review of new current/legacy profile edits

Read `R/design/design_reference.R` and `R/simulation/production_runtime.R` after root's changes. Current profile now correctly binds n70/20/50, nH300, Beta4.5/5.5, M101:200, 10 eta by4theta, commit3d0b1ae, x_for_aim1=42; legacy profile remains explicit and source-bound. `.production_formal_search_config()` checks the frozen profile and exact budgets; `.production_primary_downstream_profile()` resolves nH from that same manuscript commit and checks H0/H1 identities and .45/.60 risks. Stable-only scenario validator excludes unsupported shifts. No new scientific mismatch found in these profile edits.

Remaining integration caution is the old installed-package runner's no-argument design_reference_parameters() combined with hardcoded3862145. Root was notified. Compatibility should select legacy explicitly when available or redirect the obsolete workflow, not silently combine current and historical metadata.
