# Current-profile Aim 1 debug — completed

## Scope and qualification

Exactly two fixed-input packets (H0 and H1, one each), four paired methods per packet.
Inputs: n_S=70, supplied x=42, n_H=300, supplied M=155, moderate overlap lambda=.50,
B=B_boot=1000, kappa=.50, rho_min=.10, xi=.50, alpha_star=.05.
The point estimand is the marginal Stage 2 response-rate difference. Primary intervals are 95% Wald intervals.
M is provisional: every record is test_only=TRUE, M_source=supplied_debug,
calibration_status=not_calibrated and validation_status=not_performed.
There were no Stage 1 outcomes, complete two-stage trials, formal Aim 1 runs,
formal calibration runs or independent validation runs in this task.
The existing RCC Aim 2 job was not accessed, changed or queried here.

## Implementation

The frozen b5ae76e package is reused in an isolated private environment.
The historical debug dimension guard and Stage 1 boundary annotations are adapted;
planning, four-method conduct, outcome pairing and final inference retain their existing implementations.
The installed namespace, frozen source and existing audits are unchanged.
No package was rebuilt.

New entry: user/aim1_debug.R; adapter/checker: development/debug/aim1_current/.
Reproducible invocation controller: scripts/run/run_aim1_current_debug.R.
Contract checks: tests/aim1_current/test_contract.R.
Usage is preserved in USER_GUIDE.md. Source snapshots and original paths are in provenance/.

## Execution and results

Master seed: 2026111817. Runtime: R version 4.6.1 (2026-06-24).
The two-packet engine computation took 101.652 seconds, excluding preparation of prior RNG metadata.
Eight method executions completed, all with 155 experimental patients and 1000 valid active-branch bootstrap draws.
All six EC-based analyses used the hybrid branch; randomized-only RCT used CC-only by design.
No numerical final fallback was used. Full outcomes, fits, weights, locked IDs,
bootstrap draws and resampling indices (including duplicate observations) remain in the original method result.rds files.

Use comparison.csv for a compact result table and method_records.csv for the full records.
Under H1, Support CC increased from 34 to 44 and Matching from 86 to 99;
Planning-only retained 34 and RCT used 155. Under H0, the CC totals were 48, 96, 48 and 155.
These are workflow examples, not Monte Carlo estimates of bias, coverage, Type I error or power,
and they do not select a best method.

## Checks and audit

- All 30 saved-packet invariant checks passed (invariant_checks.csv).
- Equal patient ID and arm share probability, uniform and Y across methods.
- Support and Planning-only share their forecast and initial labels;
  Matching uses the same captured Normal prediction-score bank.
- H0 and H1 are separate primary packets. This is not the paired lock-timing sensitivity experiment.
- The two original packet manifests contain 40 files each and remain exact.
- Independent arithmetic recomputed all eight final ATEs, ESS, bootstrap SEs,
  95% CIs, one-sided p-values and phi2 values from saved data.
  Maximum absolute discrepancy: 1.99e-13 (floating-point precision).
- The contract checks reject wrong dimensions/budgets, formal qualification,
  source drift and an overlapping declared RNG state before patients.
- The saved-plan verifier performs no random draws or model fitting.
- All 177 files in the frozen b5ae76e deployment manifest remain unchanged.

The 32 new Aim 1 component states were checked against 448 supplied local schedule files
and 220000 reconstructed scheduler states for the three known RCC seeds.
The remaining remote registry files were not available locally; this is not an exhaustive
remote RNG-registry verification. See rng_coverage.json and prior_rng_sources.csv.
Prepare any future RCC task against its full applicable registry.

provenance/ preserves 522 categorized input rows (498 unique original paths),
including all 42 installed source files and the original source package, in 212 content-addressed objects.
Preservation retains original plan signatures and paths; it does not re-stamp the plan
as a portable resume task. SHA256SUMS seals this completed audit.

An earlier initialization-only attempt is preserved separately in 20261118_pair01;
it stopped before scheduler reconstruction, patient generation or method execution.
The successful pair02 contains the only two patient packets generated for this request.

Formal Aim 1 still waits for a passing independent-validation handoff and its frozen M(42).
