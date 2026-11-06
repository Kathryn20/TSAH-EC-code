# Simulation Aim 1

Aim 1 holds `x` and `M` fixed and compares Support, Matching, Planning-only and
randomized-only RCT. One replicate uses shared baselines and one working Source
PS + Normal prediction bank. Outcomes are paired by patient ID and arm; each
method retains its own recruitment, EC lock and bootstrap analysis.

## Load

Keep the supplied source tree intact. Install dependencies once if needed:

```r
install.packages(c("brglm2", "detectseparation", "jsonlite"))
```

Set `project` to the repository or clean user distribution, then load the entry:

```r
project <- path.expand("~/Desktop/TSAH-EC-user")
# If dependencies are in a private library, add it with .libPaths() first.
source(file.path(project, "user", "simulation_aim1.R"))
```

This defines functions without generating patients. Aim 1 uses repository sources;
its new functions are not exports of the existing installed `tsahec 0.1.0`.

## Configure → prepare → run

Use a new output path and a seed not reserved by another task. Supply the relevant
prior RNG schedule CSVs from both local and server runs.

```r
cfg <- aim1_config(
  output_dir = "~/tsahec_runs/aim1/example01",
  master_seed = 2026110607L,
  manuscript_commit = "f7494c47be9e8f1caee6365d8affeedfb35d93d6",
  x = 41L, M = 140L, n_H = 230L,
  R = 1L, scenario_ids = "H1", lambda = .50,
  B = 100L, B_boot = 100L,
  prior_rng_schedule_files = character() # replace with applicable CSV paths
)
plan_dir <- prepare_aim1_user(cfg)
# Preparation saves the plan/tasks/RNG schedule; it does not generate patients.
result <- run_aim1_user(plan_dir)
```

An empty prior list checks no previous schedules; it is only appropriate when
there are no applicable prior reservations. The seed shown is an example, not a
cross-machine registry guarantee. Do not reuse it for an unrelated new task.

| Input | Meaning |
|---|---|
| `x`, `M` | Supplied Stage 1 response count and positive Stage 2 E/control-information target; no M search occurs |
| `n_H` | Historical candidate count; primary setting 230; 280 remains exploratory |
| `R` | Packets per scenario; each packet executes all four methods |
| `scenario_ids` | `"H0"`, `"H1"`, or both |
| `lambda` | Aligned historical-mixture fraction, not selected EC fraction |
| `B` | Predictive cohorts in the shared planning bank |
| `B_boot` | Requested bootstrap resamples per final analysis branch |
| `master_seed`, prior schedules | Prespecified root stream and reuse checks |
| `manuscript_commit` | Exact scientific source reference, retained in the plan |

Current rules fix `n_S=68`, continuation `x=29:44`, stable baselines,
`p0=.45`, `p1=.60`, `kappa=.50`, `rho_min=.10`, `xi=.50`, and
`alpha_star=.05`. The constructor records these rules explicitly. Changing
unsupported scientific settings is rejected. Eta, theta_U and Beta priors belong
to Aim 2 planning and are not inputs to this fixed-M workflow.

## Read the output

The output root contains the saved plan, complete requested task list, RNG
schedule, task status and combined method records. Every completed packet has its
own original data, allocation, lock, outcomes, final results, bootstrap indices
and audit manifest. The combined records are the starting point for summaries;
keep unavailable quantities as missing rather than replacing them with zero.

Support/Matching have operational ESS at their checkpoint. Planning-only has
end-of-enrollment lock ESS, with operational ESS not applicable. RCT has no EC
ESS; its CC-only analysis is by design and is not a fallback. A valid empty EC
pool has ESS=0; unavailable ESS remains missing and recruitment credit is zero.

To resume the same saved task, call `run_aim1_user(plan_dir, resume=TRUE)`.
Only verified complete packets are skipped. Partial or failed packet directories
stop for investigation and are not overwritten or silently restarted.

## Scope and implementation

The current wrapper runs the stable `supplied_debug` workflow. It does not
establish a qualified M handoff, implement the shifted-baseline scenario, or
export final manuscript Tables 3–7. Fixed-input rejection rates are not complete
two-stage pi+ or Type I error/power estimates. A known internal conduct-failure
snapshot gap also remains a separate repair before formal batch deployment.

The short user entry loads `R/simulation/aim1_user_runtime.R`; scientific
functions stay in the design and simulation modules.

Core path: `prepare_aim1_plan()` → `run_aim1_replicate()` → shared packet →
four conduct paths → ID/arm outcome bank → `analyze_locked_stage2()` →
`aim1_method_record()`. See the [file map](CORE_CODE_MAP.md).

For a server job, place the same source/configure/prepare/run calls in your own
job R script and invoke it with `Rscript --vanilla your_job.R` in the allocated
compute session. Set `project` and any private library for that host; keep the
source tree intact. This guide does not submit jobs or update an active deployment.
