# Simulation Aim 1

Aim 1 fixes `x` and `M` and compares four Stage 2 methods. Stage 1 baselines are
generated unconditionally, with x supplied separately: no Stage 1 outcomes, gate
or M search is run. These fixed-input evaluations do not estimate q_j(x,m)
conditional on a realized response count or complete-design pi+ probabilities.

The current manuscript uses `n_S=70` and `n_H=300` in both aims. Aim 1 fixes
`x=42` in H0 and H1 because the reference alternative response rate is .60.
After Aim 2 passes independent validation, the primary Aim 1 comparison uses
the validated mapping's positive `M(42)`. The aligned preview below uses the
reference value `M(42)=155`.

| Method | Planning | Recruitment and EC lock |
|---|---|---|
| Support | Working Source PS + Normal prediction with support screening | Checkpoint reassessment/lock and capped CC top-up |
| Matching | Same fitted Source PS and Normal bank; matching replaces screening | Matching at its checkpoint, EC lock and capped CC top-up |
| Planning-only | Shares the Support forecast and initial allocation labels | Completes planned recruitment, then screens/locks EC; no interim reassessment or top-up |
| Randomized-only RCT | No EC planning | M E + M CC; no EC lock |

Within a replicate, methods share historical data and the candidate baseline
sequence. All four methods complete baseline-only recruitment and any applicable
EC lock before the common outcome bank is opened. Outcomes are paired by ID **and arm**; changed assignments
need not yield the same Y. Bootstrap streams are method-specific. EC usability
reviews use the simulation's DGP harmonization assumption, not a clinical
exchangeability assessment.

## Load

Use the latest complete source checkout and preserve its directory structure.
Existing ZIPs were not rebuilt by the refactor; use a distribution only when it
explicitly matches the intended source version. Install dependencies once if needed:

```r
install.packages(c("brglm2", "detectseparation", "jsonlite"))
```

Change `project` to the checkout's location; add any private library first:

```r
project <- path.expand("~/Desktop/TSAH-EC-code")
# Example, if dependencies are in this private library:
# .libPaths(c(path.expand("~/Library/R/tsahec-library"), .libPaths()))
source(file.path(project, "user", "simulation_aim1.R"))
```

Loading defines interfaces only; it generates no patients and runs no tests or
pilots. Aim 1 uses repository sources. These new APIs are not exports of the
existing installed `tsahec 0.1.0` package.

## Configure → prepare → run

Choose a new output directory and a prespecified seed not reserved by another
task. Collect applicable local/server schedule CSVs; only supplied files are
checked, and each must contain `rng_state`. For example, after copying schedules
into a registry directory:

```r
registry <- path.expand("~/tsahec_runs/prior_rng")
prior_csv <- list.files(
  registry, pattern = "^(rng_schedule|rng_streams)[.]csv$",
  recursive = TRUE, full.names = TRUE
)
# Confirm this list includes the applicable local and server reservations.
prior_csv
```

An empty list checks no previous schedules; it is appropriate only when there
are no applicable reservations. The seed below is an example, not a guarantee
of cross-machine independence. Replace the output/seed for an unrelated new task.

```r
cfg <- aim1_aligned_reference_config(
  output_dir = "~/tsahec_runs/aim1/n70_reference_preview01",
  master_seed = 2026111001L,
  scenario_ids = "H1", R = 1L, lambda = .50,
  B = 100L, B_boot = 100L,
  prior_rng_schedule_files = prior_csv
)
plan_dir <- prepare_aim1_user(cfg)
```

Preparation checks inputs and saves the plan, task list, truth and named RNG
states. It generates no patients, predictive cohorts or bootstrap samples.
The following call starts execution:

```r
result <- run_aim1_user(plan_dir)
```

| Input | Meaning |
|---|---|
| `x`, `M` | Supplied Stage 1 response count and positive Stage 2 E/control-information target; M is not total Stage 2 enrollment |
| `n_H`, `lambda` | Historical candidate count and aligned-mixture fraction. The aligned preview fixes n_H=300 and accepts lambda as an input. |
| `scenario_ids` | Stable primary H0: p_E=p_C=.45, ATE=0; H1: p_E=.60, p_C=.45, ATE=.15. Use `c("H0", "H1")` for both |
| `R` | Packets per scenario; each packet runs all four methods. R=10 with both scenarios gives 20 packets / 80 method analyses |
| `B`, `B_boot` | Predictive cohorts in the shared planning bank; requested bootstrap draws per analysis branch |
| `master_seed`, prior schedules | Prespecified root seed and component-state reuse checks against supplied CSVs |
| `manuscript_commit` | The aligned preview reads the Aim 2 source revision and records it in the plan |

The aligned preview records the Aim 2 boundaries `r_L=20` and `r_U=50`. Its
stable-baseline settings use p0=.45, p1=.60, kappa=.50, rho_min=.10, xi=.50,
and alpha_star=.05. Eta, theta_U and the Beta priors determine `M(x)` in Aim 2.
The earlier `aim1_config()` profile uses n_S=68 and continuation x=29:44.

## Read the output

```r
result$task_status
result$method_records[, c(
  "method", "planning_ess", "n_cc_plan", "n_e_final", "n_cc_final",
  "ess_op", "ess_lock", "final_ec_ess", "N2", "ate", "se",
  "ci_lower", "ci_upper", "ci_available", "phi2", "analysis_status"
)]
```

| Location under `plan_dir` | Contents |
|---|---|
| `user_plan.rds`, `user_context.rds`, `rng_schedule.csv` | Frozen inputs/tasks, entry identity and RNG schedule |
| `task_status.csv` | Status of every requested packet |
| `method_records.csv` | Combined method rows, written only after all packets complete |
| `<task_id>/` | `replicate.rds`, `shared_packet.rds` and `artifact_manifest.csv`: packet result, common data/prediction bank and audit hashes |
| `<task_id>/methods/<method>/result.rds` | Recruitment/lock, outcomes, final analysis, bootstrap indices and audit |

Each method directory also has `trial_completed.csv`, `locked_ec_ids.csv`,
`final_weights.csv`, `bootstrap_draws.csv` and `outcome_pairing.csv`. Bootstrap
indices are retained in the RDS analysis object, not the draw-summary CSV.

| Fields | Interpretation |
|---|---|
| `planning_ess`, `n_cc_plan` | Forecast EC information and initial CC target |
| `ess_op`, `ess_lock`, `final_ec_ess` | Checkpoint, membership-lock and final-analysis EC information |
| `delta_ess`, `ess_below_plan` | Operational minus planning ESS, and whether that paired difference is negative; only applicable to Support/Matching |
| `N2`, `saved_n_vs_rct`, `saving_pct_vs_rct` | Stage 2 enrollment n_E+n_CC; savings 2M−N2 and 100(1−N2/(2M)). Stage 1 and historical patients are excluded |
| `ate`, `se` | Risk-difference estimate and bootstrap SE from the final analysis branch |
| `ci_lower`, `ci_upper`, `ci_level`, `ci_covers_truth` | Primary two-sided **95% Wald CI**, its recorded level and truth coverage in new runs |
| `ci90_lower`, `ci90_upper`, `ci90_covers_truth` | Supporting two-sided **90% Wald CI** and its truth coverage |
| `p_one_sided`, `phi2` | One-sided p-value and comparative decision; phi2=1 indicates rejection |
| `analysis_status`, `ci_available`, `fallback_reason` | Analysis/inference status, interval availability and reason for EC non-use or fallback |

New runs report `ate ± qnorm(.975) * se` as the primary 95% interval in Tables
6–7, and retain `ate ± qnorm(.95) * se` as the supporting 90% interval.
The one-sided alpha_star=.05 decision is unchanged; `phi2=1` can accompany a
95% interval containing zero. Both intervals use the final hybrid or CC-only
branch. Unavailable inference retains missing endpoints and coverage.

Earlier packages and the running Mac mini R100 handoff retain their original
90% output. Read each record's `ci_level`; do not relabel old bounds as 95% or
mix levels in a coverage summary. A 95% interval for a saved valid analysis can
be calculated from its final ATE and SE without repeating bootstrap; keep that
derived report separate from the original audit.

Planning-only has no operational ESS; `ess_lock` is measured after recruitment.
RCT has no EC ESS and uses CC-only analysis by design. Valid empty pools have
ESS=0 in planning/operational/lock records; unavailable ESS remains NA with zero
recruitment credit where applicable. Final CC-only analysis has `final_ec_ess=NA`
because ECs are not used. Do not replace these missing values with zero.

EC methods retain whole-analysis CC-only fallback: a hybrid numerical/inference
failure causes recomputation of the CC-only point estimate and complete bootstrap.
Failed hybrid draws are retained; branches are not mixed. Attempted/valid draw
counts are recorded separately by branch, so total attempts can exceed B_boot.
If CC-only inference is also unavailable, `analysis_status="no_valid_inference"`,
phi2=0 and SE/CI/p are missing; this is distinct from valid non-rejection.

One row represents one method in one packet. Summaries retain requested task
counts and disclose evaluable counts. Coverage at each reported CI level uses
valid intervals with defined truth; CI availability uses requested packets per
method/scenario. The four paired methods are not four independent replicates.

## Running boundaries

Software/data errors stop execution and preserve status plus `user_failure.rds`
at the root and, when available, `<task_id>/failure.rds`. Earlier complete packet
audits remain; the root combined CSV may not exist. Do not present successful
packets alone as the complete requested R.

`run_aim1_user(plan_dir, resume=TRUE)` verifies/skips complete packets and runs
unstarted ones under the original plan. Partial/failed packets are not retried.
Keep the output location, source, runtime and prior registry unchanged; changing
R, M, budgets or seed requires a new plan. Completed packet audits are sealed:
save later plots/summaries elsewhere rather than adding files to those directories.

This source-side runner is serial: use **one controller per plan directory**.
For a server job, put the same source/configure/prepare/run calls in a job script
and invoke `Rscript --vanilla your_job.R` in the allocated compute session. Set
the host's project/library paths; this is not a Slurm-array dispatcher and does
not update active deployments.

## Current scope

Runs are stable-baseline `supplied_debug` evaluations. Qualified Aim 2 M handoff,
the shifted-baseline scenario and final Tables 3–7 exporters are not implemented
here. Fixed-input Stage 2 rejection performance does not certify complete-design
calibration. The known internal conduct-error snapshot gap remains a separate
repair before formal batch deployment.

Core path: `prepare_aim1_plan()` → `run_aim1_replicate()` → shared packet →
four outcome-blind conduct paths → ID/arm outcomes → `analyze_locked_stage2()` →
`aim1_method_record()`. See the [function/file map](CORE_CODE_MAP.md).
