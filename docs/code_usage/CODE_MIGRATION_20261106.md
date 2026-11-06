# Design / simulation responsibility migration

This change reorganizes maintained source files. Scientific function names and
expressions are retained. Source identities change for new tasks; historical
plans/audits and active server deployments keep their original versions.

| Previous file | Current file | Responsibility |
|---|---|---|
| `R/design/prototype_source.R` | `R/design/source_ps.R` | Source PS, source odds, weighting and balance |
| `R/design/prototype_analysis.R` | `R/design/final_analysis.R` | ATE, bootstrap, final review and whole-analysis fallback |
| `R/design/prototype_ec.R` | `R/design/ec_information.R` | EC forecasting, screening, ESS and initial CC requirements |
| same file | `R/simulation/stage2_implementation.R` | `implement_stage2()` and synthetic-review compatibility adapter |
| `R/design/aim1_methods.R` | `R/design/matching_planning.R` | Matching forecast from the shared fitted score/prediction bank |
| same file | `R/simulation/stage2_comparators.R` | Matching and planning-only simulation execution |
| `R/simulation/prototype_data.R` | `R/simulation/data_generation.R` | DGP truth, baselines and outcomes |
| `R/common/prototype_core.R` | `R/common/runtime_support.R` | Counts, dependencies, RNG, audit and errors |
| same file | `R/design/design_config.R` | Legacy-compatible configuration and baseline input contracts |
| `R/common/production_runtime.R` | `R/simulation/production_runtime.R` | Source-bound qualified simulation execution/contracts |
| `R/workflows/aim1_user_runtime.R` | `R/simulation/aim1_user_runtime.R` | Source-side user configuration, batch execution and completed-task resume |
| Aim 2 helper functions in `user/simulation_aim2.R` | `R/simulation/aim2_user_runtime.R` | Source-side user configuration and unchanged package-controller dispatch |

The two `user/simulation_aim*.R` paths remain the front doors. Both are short,
definitions-only files; they load no engine, package, patient data, test or pilot
until explicit preparation/execution requests.

## Boundary rules

- `design`: given data, calculate the trial decision/plan/estimate. Predictive
  draws, randomization and bootstrap remain part of design/analysis.
- `simulation`: generate virtual patient X/Y, supply synthetic DGP assumptions,
  consume candidate sequences and orchestrate one Stage 2 or complete trial.
- `calibration` / `validation`: reuse trial execution for their separate outer
  tasks. Validation does not import candidate search.
- `common`: shared infrastructure. `reporting`: exports saved records.

`implement_stage2()` is explicitly a simulation adapter, not an automatic
clinical review service. The actual recruitment, checkpoint, lock and top-up
rules remain in `R/design/design_recruitment.R`.

`prototype_config()` retains its historical defaults for compatibility. The
primary scientific settings are in `design_reference_parameters()` and explicit
study plans. No primary setting or fallback policy changed in this migration.

## Compatibility and new plans

Public function names and root loader entry paths remain. Maintained callers use
canonical files. The source manifest also resolves a small explicit set of old
basenames for compatible loaders. Deleted old implementation paths are not kept
as extra copies that can silently import simulation into design.

These aliases do not rewrite a saved fingerprint. An old frozen plan that points
to moved files is stale and stops before execution. Prepare a separate new plan
for the new source version; do not replace a source tree used by an active task.

The old code-layout test entry delegates to the current responsibility suite;
its point-in-time implementation is preserved in the pre-change snapshot.
Historical test/audit results retain their original meaning.

## User input and package boundary

The Aim 2 front end now rejects unknown/missing configuration fields. Preview
also rejects non-NULL `rng_registry_dir` / `validation_seed`, because its old
controller would not consume them. Formal budget/grid/readiness checks and the
underlying package controller remain unchanged.

Future package collection is explicit: production engine + Aim 1 engine + Table 8.
It excludes source-tree user controllers, tests, pilots and historical results.
The package scaffolding is prepared; no package was staged, built or installed.
Existing ZIPs/packages remain their original versions.

The migration plan and before-state source snapshot are preserved under
`results/code_responsibility_refactor/20261106_design_simulation01/`.
See the [function map](CORE_CODE_MAP.md), [user guide](../../user/README.md) and
[package API plan](PACKAGE_API_PLAN.md).
