# TSAH-EC-code

Code and simulations for the Two-Stage Adaptive Hybrid with External Controls (TSAH-EC) design.

## Installed R package user manual

The [Simulation Aim 2 user manual](docs/code_usage/AIM2_PACKAGE_USER_MANUAL_ZH.md)
covers the supplied `tsahec 0.1.0` source package, its companion runner,
RStudio installation, parameter entry, small previews, server acceptance,
checkpoint/resume, formal calibration and independent validation, Table 8,
and the handoff of a validated target to Aim 1. It includes verified file
hashes and pinned links to the companion scripts on their existing work branch.
Server installation and acceptance remain pending. The formal workflow requires
the frozen search, prior RNG records and resource checks described in the manual.

## Start with the code layout

The main implementation is grouped under `R/common`, `R/design`,
`R/simulation`, `R/calibration` and `R/validation`. Debug workflows, numerical
pilots and batch preflight tools are under `development/`; automatic checks
remain in `tests/`. See the [current code navigation guide](docs/CODE_LAYOUT_GUIDE_ZH.md)
for module responsibilities and loading entry points. Existing `R/load_*.R`
entry points remain available. The clean simulation runtime is loaded with
`source("R/load_trial_runtime.R")`; the legacy `load_simulation.R` entry also
provides its original debug input builder.

Command-line implementations are grouped in `scripts/run/` and
`scripts/verify/`, with thin compatibility wrappers at the old paths. Historical
reports and source fingerprints retain their original identities; a directory
migration does not qualify a planning map as calibrated or resolve the outstanding
formal readiness and resource prerequisites.

For the current execution mechanism, separated inputs, component RNG streams,
checkpoint/resume and audit rules, read [当前运行机制](docs/code_usage/CURRENT_RUN_MECHANISM_ZH.md).
Use the [current function index](docs/code_review/CURRENT_FUNCTION_INDEX_ZH.md)
to locate implementations, and the [migration record](docs/CODE_LAYOUT_MIGRATION_20261028_ZH.md)
for the checks already completed. The current real winner remains null; these
documents do not authorize or certify a formal calibration/validation run.

The production/kernel qualification adapter P1 is now fixed without relaxing
the debug validator. Outer and kernel designs are retained separately in the
audit; see the [P1 fix and local checks](docs/PRODUCTION_P1_FIX_20261028_ZH.md).
Formal resource/preflight requirements remain outstanding. No formal calibration
or validation was executed for this fix.

Batch 8 adds isolated working Source PS versus oracle population-density-ratio diagnostics/planning and nested B/B_boot precision pilots. See [the Batch 8 report](docs/SOURCE_PRECISION_PILOT_BATCH8_ZH.md). Two baseline packets supported 12 working fixed-input Stage 2 paths and 12 frozen-data bootstrap jobs; the oracle never enters final analysis. These conditional diagnostics do not certify numerical precision or change production budgets. No formal calibration or validation was run.

Batch 7 connects the production calibration evidence producer, recomputing adapter, winner/frozen-design handoff and explicit independent-validation dispatcher. See [the Batch 7 report](docs/CALIBRATION_VALIDATION_HANDOFF_BATCH7_ZH.md). Local/synthetic checks and 30 calibration-handoff plus 10 independent-fixture debug trials passed their engineering checks; the actual selection remains null and the fixture classification is inconclusive. Formal calibration and formal validation executions are both zero.

Batch 4 now adds serial repetition, explicit component streams, checkpoint/resume,
honest-denominator summaries, and small workflow/runtime pilots. See
[the Batch 4 report](docs/SIMULATION_BATCH4_ZH.md). Its 70 completed executions
are implementation/cost checks using a test-only mapping, not calibration or
independent validation.

Batch 5 adds candidate mapping/reference screening, paired complete-hybrid
evaluation, Monte Carlo bounds and debug-only rule selection. See
[the Batch 5 report](docs/HYBRID_CALIBRATION_BATCH5_ZH.md). The authorized
six-pair subgrid advanced three mappings; 120 candidate-level executions
completed with an empty selection under the R20 debug budget. No formal
calibration or independent validation has been run.

Batch 6 adds frozen-design handoff/readiness and an independent validation
workflow. The real null selection stops the formal entry before RNG/data
generation (zero formal trials). A predeclared unselected manuscript fixture
completed 40 fresh validation_debug trials with an inconclusive debug
classification. See [the Batch 6 report](docs/INDEPENDENT_VALIDATION_BATCH6_ZH.md).
Formal calibration evidence/production handoff remains a prerequisite; this
workflow result is not formal independent validation.

## Design overview

Adapted from Section 2 (Design Overview) of the Overleaf manuscript.

TSAH-EC is a seamless two-stage trial organized into three design modules. The clinical stages describe patient enrollment: Stage 1 is a single-arm experimental cohort, and Stage 2, if reached, is a hybrid randomized controlled trial (RCT). The modules describe when evidence is generated, when the Stage 2 plan is selected, and when that plan is executed and analyzed. Before trial initiation, the historical source, external-control (EC) selection and use rules, recruitment adaptations, and final analysis are prespecified. ECs therefore inform the design prospectively rather than being added after outcomes are examined.

### Module 1: Stage 1 evidence and interim decision

Stage 1 enrolls $n_S$ experimental patients and applies the prespecified response-count rule. The trial stops for futility, stops with a benchmark-based early positive program decision, or continues to Stage 2 planning. If the trial continues, the observed number of Stage 1 responders and baseline covariates inform Module 2.

### Module 2: Post-continuation Stage 2 design planning

Module 2 occurs after the Stage 1 lock and before Stage 2 enrollment. The observed number of Stage 1 responders is first used to select and fix $M$, which defines both the Stage 2 experimental enrollment target and the control-information target. Effective EC information is then predicted to determine the initial randomized concurrent-control (CC) target, $n_{CC}^{\mathrm{plan}}$. The resulting $M:n_{CC}^{\mathrm{plan}}$ ratio defines the initial concealed Stage 2 allocation plan.

### Module 3: Stage 2 hybrid RCT implementation and confirmation

Stage 2 begins under the initial allocation plan. At the prespecified enrollment fraction $\kappa$, an outcome-blind reassessment uses baseline data from accrued experimental (E) and CC patients to lock the unique EC set and determine whether a one-way capped CC top-up is needed. Enrollment continues to $n_E=M$ and $n_{CC}=n_{CC}^{\mathrm{final}}$, followed by follow-up and database lock.

After database lock, the final analysis combines randomized CCs with locked ECs reweighted toward the complete Stage 2 randomized population to estimate the primary average treatment effect (ATE) risk difference. If no ECs were locked or EC use is ruled out under the prespecified criteria, the analysis uses randomized CCs alone.

## Single complete-trial simulation: batch 3

The single-trial runner now jointly generates Stage 1 baselines and responses,
applies the gate, queries a precomputed complete mapping, and reuses the D1-D6
Stage 2 rules. See [`docs/COMPLETE_TRIAL_BATCH3_ZH.md`](docs/COMPLETE_TRIAL_BATCH3_ZH.md).
The implementation follows Overleaf commit `3862145`; no manuscript or existing
design formula was changed.

```r
source("R/load_simulation.R")
inputs <- build_complete_trial_debug_inputs()
trial <- do.call(simulate_complete_trial,
                inputs[c("target_rule", "design_spec", "scenario_spec", "run_spec")])
```

The predeclared seed `20261026` generated `x=44` among `n_S=68`; mapping lookup
gave `M=140`, initial CC=50 and final CC=62, with 106 locked ECs and 270 new
patients in total. This is a **test-only single-candidate mapping** (only
`m=140`, genuine PreP for all continuation counts), not the paper's full
`140:200` search, a selected design, or calibration/validation evidence.

The audit is in `results/complete_trial_debug/seed_20261026/`; local tests and
complete/historical exact replays are recorded in
`results/complete_trial_verification/20261026T223502Z/`.
Stage 1 X/Y and conditional probabilities are saved, unused candidates are not
enrollment, and not-run Stage 2 inference/ESS remain NA. The old ten streams
are unchanged; a new factory appends a separate Stage 1 outcome stream.

To run a single debug trial, choose a new directory:

```sh
/opt/homebrew/bin/Rscript examples/single_complete_trial.R results/complete_trial_debug/new_single_trial
```

The GitHub copy carries the two binary RDS files as base64 transport. Restore
them and the historical regression snapshot before checking the saved audit:

```sh
/opt/homebrew/bin/Rscript scripts/restore_audit_rds.R
/opt/homebrew/bin/Rscript scripts/restore_complete_trial_audit.R
/opt/homebrew/bin/Rscript scripts/verify_complete_trial.R
```

These are finite implementation checks and same-seed replays, not an outer
simulation study. Existing different RDS files and historical audit packets
are never overwritten.

## D1-D6 design functions: batch 2

The current design review follows remote Overleaf commit `df9e585`.
See [`docs/DESIGN_BATCH2_REVIEW_ZH.md`](docs/DESIGN_BATCH2_REVIEW_ZH.md)
for the D1-D6 file map, purpose/inputs/outputs, manuscript rules, A/B/C
classification and limitations. Load the design rules without a DGP or
replicate/calibration controller using:

```r
source("R/load_design.R")
reference <- design_reference_parameters()
stage1_gate(41, reference$n_S, reference$r_L, reference$r_U)
```

The paper's current working settings are `n_S=68, r_L=28, r_U=45`, E
`Beta(1,1)`, C `Beta(9,11)`, and candidate `M=140:200`. Threshold grids are
exposed by `design_reference_parameters()`; no threshold pair or target is
selected by that helper. The illustrative pair `.93/.35` is not calibrated.
`freeze_target_map()` seals a **planning mapping** for integrity-checked lookup;
it does not freeze or certify a calibrated complete design.

The three first-batch config classes and `TrialRecord` have not been implemented.
This batch uses explicit D1/D2 arguments and a minimal compatibility interface
for existing Stage 2 config lists. New operational/final review interfaces
require explicit outcome-blind declarations with provenance and reviewed IDs;
the numerical code does not determine clinical harmonization criteria.

Run the finite checks and one historical same-seed replay in a **new** directory:

```sh
/opt/homebrew/bin/Rscript scripts/install_prototype_dependencies.R
/opt/homebrew/bin/Rscript scripts/restore_audit_rds.R
/opt/homebrew/bin/Rscript scripts/verify_design_batch2.R
```

These commands do not run a full target-map search, complete-trial simulation,
calibration or independent validation. Historical audit files and their original
source-version labels are protected. The historical example below remains a
debug regression fixture, not the current paper's working fixed-input setting.

## Historical fixed-input EC-to-ATE prototype

The **historical fixed-input EC-to-ATE prototype** is documented in
[`docs/PROTOTYPE_FUNCTION_GUIDE_ZH.md`](docs/PROTOTYPE_FUNCTION_GUIDE_ZH.md) and
[`docs/FIXED_INPUT_PROTOTYPE_SPEC.md`](docs/FIXED_INPUT_PROTOTYPE_SPEC.md).
It uses `n_S=49, x=30, M=52`, manuscript commit `254281e`, and one synthetic
reference-alternative trial. It implements baseline-only EC forecasting,
initial CC planning, concealed quota randomization, the first simultaneous
checkpoint, EC screening/review/lock, capped CC top-up, final source weighting,
hybrid ATE and stratified-bootstrap inference, with deterministic fallback.

Run from the repository root with the native R installation:

```sh
/opt/homebrew/bin/Rscript scripts/install_prototype_dependencies.R
/opt/homebrew/bin/Rscript tests/run_prototype_tests.R
/opt/homebrew/bin/Rscript examples/fixed_input_replicate.R
```

Dependencies are installed in the ignored, project-local `.prototype-lib/`.
The estimator uses ordinary logistic regression first, explicit separation
detection, and one Firth mean-bias-reduction retry (`brglm2`, `AS_mean`).
See the [package authors' documentation](https://search.r-project.org/CRAN/refmans/brglm2/help/brglm_fit.html).
Unit tests use base R, so `testthat` is not required.

The debug controls are `B=50`, `B_boot=100`; these are **not production budgets**.
At `alpha_star=.05`, the manuscript's reported two-sided interval is nominally
90%. The audit packet in `results/fixed_input_prototype/seed_20261026/` includes
all input baselines, allocations and lock IDs, outcomes generated after lock,
fit/retry/fallback events, bootstrap estimates and indices, named RNG streams,
source checksums, package/session metadata, and stage timings. Existing output
directories are protected from accidental overwrite. Give the example a new
directory argument to retain another same-seed replay.

The GitHub copy transports the binary `replicate.rds` as
`results/prototype_delivery/replicate_20261026.rds.base64`. Restore the original
byte-identical file (checked against the audit manifest) with:

```sh
/opt/homebrew/bin/Rscript scripts/restore_audit_rds.R
```

All other audit files are directly readable in the repository. Restoring this
snapshot runs no simulation and never overwrites an existing different file.

Statistical numerical failures follow the frozen fallback chain. Terminal
CC-only inference failure has known `phi2=0`, `analysis_status=no_valid_inference`,
and no CI/p-value. A data/software error stops and saves a same-seed recovery
snapshot, and is never counted as a statistical non-rejection. Named RNG streams
restore supported caller RNG states; Box-Muller/user-supplied RNGs are rejected
before mutation because hidden state cannot be restored safely.

This is a **single debugging replicate**, not conditional `q_j` estimation,
complete-design calibration, independent validation, or evidence of power or
coverage. Feasibility of a current candidate search must be assessed separately
under its own recorded priors and grid. The manuscript now specifies planned
calibration/validation budgets; representative runtime, inner-draw stability,
and the working-versus-oracle pilot remain unverified.

### Earlier planning-only example

This example implements the planning probabilities in manuscript Section 4.1 and Supplement S1, with the user-selected control prior changed to **Beta(0.45, 0.55)**. Its mean is 0.45 and its concentration is **k = 1**; it is a broad, U-shaped prior, not a prior concentrated near 0.45. The experimental prior remains Beta(1,1).

The fixed input is `n_S = 49`, `x = 30`. Working thresholds are `eta = 0.95`, `theta_U = 0.55`, and `theta_L = 0.10`; every integer candidate from 1 through 150 is evaluated, with no grid expansion. These settings have not undergone complete-design calibration and do not establish error control or power.

Files:

- `R/design/planning_helpers.R`: beta-binomial predictive masses, PoP, PreP, configurable experimental/control priors, and target selection with optional prespecified expansion. Integer experimental posterior shapes use a finite beta-function sum; noninteger shapes use adaptive integration.
- `R/design/target_size_planning.R`: all-continuation-path target mapping and Section 4.2 probability aggregation from supplied full-Stage-2 q0/q1 values. Missing q values return pending calibration, not a calibrated M.
- `docs/section4_review.md`: manuscript-to-code correspondence and remaining calibration dependencies.
- `examples/fixed_input_target_size.R`: runnable example and alternative working-threshold summaries.
- `tests/validate_target_size_planning.R`: independent numerical integration checks and input/threshold checks.
- `results/target_size_example/`: candidate-level PreP and run summary with configuration, source checksums, and R session information.

Run from the repository root using base R; no extra R packages are needed:

```sh
Rscript tests/validate_target_size_planning.R
Rscript examples/fixed_input_target_size.R
```

On the current Mac, use `/opt/homebrew/bin/Rscript` explicitly: the older `/usr/local/bin/Rscript` is incompatible with this machine and shadows the native Homebrew installation.

| Candidate m | PreP (eta = 0.95) |
|---:|---:|
| 20 | 0.4987505 |
| 40 | 0.5294207 |
| 60 | 0.5451554 |
| 70 | 0.5495800 |
| 71 | 0.5502377 |
| 80 | 0.5539032 |
| 100 | 0.5606521 |
| 120 | 0.5658150 |
| 150 | 0.5713238 |

At working `theta_U = 0.55`, the smallest qualifying candidate is **M = 71**. Every candidate from 1 through 70 fails the threshold. At alternative working `theta_U = 0.50`, the smallest qualifying candidate is 21; at `theta_U = 0.60`, there is no qualifying candidate within 1:150 and `M = 0` records this status, not a proposed enrollment size. The earlier 80:150 search returned the lower bound 80 at theta_U = 0.55 because it excluded smaller candidates. Numerical failures raise errors and are not treated as zero PreP. Candidate-level PreP need not be monotone.

The single-count planning example accepts a supplied Stage 1 count. Section 4.2 target maps and aggregation equations are implemented separately. Joint Stage 1 generation and a single complete-trial path are now implemented in batch 3 above; complete-design probability estimation and validated design selection remain pending. EC planning, Stage 2 conduct and final ATE inference are shared with the earlier fixed-input prototype. The planning implementation passed independent adaptive-integration checks; the displayed historical planning values also agree with a separate Python quadrature calculation to the shown precision.
