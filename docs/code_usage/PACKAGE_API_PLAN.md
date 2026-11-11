# R package API and construction plan

Status: construction scaffold updated; package staging, build, installation and
installed-namespace acceptance have **not** been performed for this refactor.
Current installed packages and active server deployments remain unchanged.

## Single source of implementation

Maintained modules remain grouped by responsibility under `R/design/`,
`R/simulation/`, `R/calibration/`, `R/validation/`, `R/common/` and `R/reporting/`.
The one maintainer command, `scripts/package/stage_tsahec.R`, collects the explicit
`package` scope from `R/source_manifest.R` and prepares standard package sources.
It does not maintain independent copies of scientific functions.

The `package` scope consists of the production engine, the Aim 1 engine and
Table 8 reporting. User scripts and source-side user batch helpers are excluded,
along with tests, debug fixtures, pilots, historical audits and resource probes.
The Aim 1, Calibration and Validation user entries stay in `user/`; their source-tree dispatch is
not silently exported as an installed-package API.

## Public functions

Existing public names are retained. The future build adds only the two Aim 1
engine functions below to the existing exported set; the additions are not
available in an old installed package merely because these source files changed.

| Purpose | Public functions |
|---|---|
| Fixed-input Aim 1 plan and one four-method packet | `prepare_aim1_plan()`, `run_aim1_replicate()` — additions for the future build |
| Stage 1 and target mapping | `stage1_gate()`, `build_design_target_map()`, `freeze_target_map()`, `query_target_size()` |
| Complete-trial scenario/execution/audit | `prepare_simulation_scenario()`, `simulate_complete_trial()`, `write_complete_trial_audit()` |
| Batch execution and summaries | `prepare_trial_batch()`, `run_trial_batch()`, `read_trial_batch()`, `summarize_trial_records()` |
| Calibration | `prepare_calibration_candidates()`, `prepare_hybrid_calibration()`, `run_hybrid_calibration()`, `freeze_calibration_winner()` |
| Independent validation | `check_validation_readiness()`, `make_independent_validation_plan()`, `run_independent_validation()`, `read_independent_validation()` |
| Table 8 export | `export_table8()` |

Source PS fitting, EC prediction/screening, weighting, recruitment state,
checkpoint/lock/top-up, ATE/bootstrap helpers, internal record builders and
provenance validators remain internal. Their availability to the package engine
does not require exporting every helper.

## Namespace and provenance adaptations

The build copies canonical implementation modules after checking their Git blob
IDs against explicit source metadata. It records original and installed-source
hashes separately, so package-specific path adapters are visible.

- `tsah_source_files()` resolves a declared scope inside the installed sealed
  source copy and verifies its hashes; it does not search a working directory.
- The installed `.aim1_sources()` resolves the `aim1` scope. The repository-only
  implementation is removed in staging, avoiding namespace load-order ambiguity.
- Formal calibration/validation retain explicit RNG registry and source checks.
- Repository `.prototype-lib` initialization is removed from the package variant.
- Repository loaders and top-level source scripts are not imported as package
  modules. Loading the future package must not generate patients, execute a
  workflow/test, start a candidate search or write results.

The build scaffold keeps the existing declared dependencies: `brglm2`,
`detectseparation`, `jsonlite`, and the R-recommended/base packages `parallel`,
`stats`, `tools` and `utils`. Runtime outputs belong in a user-supplied directory,
not in the installed package directory.

## Required later package acceptance

A separate authorized package task must decide the new version, prepare its
source metadata, build and install into an isolated library, then test from
outside the repository. It must verify exported APIs, no-load side effects,
installed-source fingerprints, a saved-record Table 8 reproduction and necessary
fixed-seed execution/audit checks. The current static scaffold changes do not
establish that these installation tests passed.

Aim 1 remains the stable-baseline supplied-debug-M engine. Qualified Aim 2 M
handoff, shifted-baseline evaluation and final Tables 3–7 exporters are separate
scientific/implementation tasks; package construction must not relabel them as
complete or relax the formal eligibility checks.
