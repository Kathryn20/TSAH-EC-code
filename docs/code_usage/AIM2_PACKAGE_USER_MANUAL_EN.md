# Simulation Aim 2

Aim 2 evaluates complete two-stage rules:
**PreP maps → reference screening → full hybrid trials → selection → frozen-rule
independent validation**. A rule is a complete `M(x)` table, not one fixed M.
Each trial generates Stage 1 data, applies the gate, and queries its own x.

For the latest manuscript settings, start with the
[n_S=70 calibration configuration and readiness review](AIM2_N70_CALIBRATION_USER_MANUAL_EN.md).
The installed-package execution example below uses the earlier profile.

## Current n_S=70 reference search

From the project root, run the versioned exact reference search in RStudio:

```r
source("user/aim2_reference_n70.R")
aim2_n70_reference_config()
out <- path.expand("~/tsahec_runs/aim2_n70_reference01")
run_aim2_n70_reference(out)
read.csv(file.path(out, "first_pass_by_pair.csv"))
```

Choose a fresh output path. The equivalent terminal command is:

```bash
Rscript --vanilla user/aim2_reference_n70.R "$HOME/tsahec_runs/aim2_n70_reference01"
```

| Setting | Value |
|---|---|
| Stage 1 | `n_S=70`, `r_L=20`, `r_U=50` |
| Reference response rates | `p0=.45`, `p1=.60` |
| Planning priors | Experimental `Beta(1,1)`, control `Beta(4.5,5.5)` |
| Search | `eta=(90:99)/100`, `theta_U=c(.50,.80)`, `M=L:200` for each `L=100:200` |
| Reference checks | One-sided Stage 2 nominal level `.05`, overall `H0<=.05` and `H1>=.80` |
| Historical candidate pool | `n_H=300` for subsequent hybrid simulation |

The entry saves the settings and manuscript commit, the PreP and Stage 2
reference probabilities, the complete floor scan, and the first passing
`M(x)` maps. At `L=155`, `eta=.91` and `.92` with `theta_U=.50` first pass.
The `.91` map uses `M(36)=162` and `M(37:49)=155`, with `M=0` for `x=21:35`.
Its H1 reference expected enrollment is 352.82. The reference calculation uses
independent Stage 2 binomial samples. The 300 historical candidates enter
the downstream EC, ESS, and recruitment procedures in a hybrid run.

Aim 1 uses the same `n_S=70` and `n_H=300`, with the fixed response count
`x=42`. The reference map supplies `M(42)=155` for its preview. The primary
comparison requires a positive `M(42)` from the independently validated rule.

## Install and load the earlier package workflow

Install the supplied package once; select `tsahec_0.1.0.tar.gz` in the dialog:

```r
install.packages(c("brglm2", "detectseparation", "jsonlite"))
install.packages(file.choose(), repos = NULL, type = "source")
```

Keep the user source tree intact and load its entry:

```r
project <- path.expand("~/Desktop/TSAH-EC-user")
# Add a private package library with .libPaths() first if applicable.
source(file.path(project, "user", "simulation_aim2.R"))
```

Sourcing only defines functions. It privately loads the existing Aim 2 controller;
preparation/execution use the installed `tsahec` runtime and its provenance.

## Configure → prepare → run a preview

```r
cfg <- aim2_config(
  output_dir = "~/tsahec_runs/aim2/example01",
  calibration_seed = 2026110608L,
  n_S = 68L, r_L = 28L, r_U = 45L,
  p0 = .45, p1 = .60,
  M_range = 140:200, eta_grid = .93, theta_U_grid = .45,
  R_calibration = 5L, R_validation = 0L,
  B = 100L, B_boot = 100L,
  x_for_aim1 = 41L
)
plan_dir <- prepare_aim2_user(cfg, mode = "local_preview")
read.csv(file.path(plan_dir, "plan_summary.csv"))
read.csv(file.path(plan_dir, "reference_shortlist.csv"))
# Only the following call generates trial data:
result <- run_aim2_user(plan_dir)
```

Use a new output path and prespecified seed for each new task. Preparation computes
exact PreP/reference quantities but no patients or bootstrap samples. If no rule
advances through reference screening, execution reports that state without trials.
The preview is test-only and performs no independent validation. The preview entry rejects non-NULL `rng_registry_dir` or `validation_seed` because
the legacy preview controller would not use them. Use an externally checked new
seed and keep its saved schedule. The formal cross-machine registry guard is
not automatically provided by this preview. Unknown or missing configuration
fields are rejected before dispatch.

| Input | Meaning |
|---|---|
| `n_S`, `r_L`, `r_U` | Stage 1 size; futility at x<=r_L, early positive at x>=r_U |
| `M_range` | Fixed positive target grid; no expansion during a run |
| `eta_grid` | Posterior-superiority threshold(s) inside PreP |
| `theta_U_grid` | Minimum PreP threshold(s) for selecting M |
| `R_calibration` | Complete trials per shortlisted rule per H0/H1 scenario; preview 1–200 |
| `R_validation` | Must be 0 for preview |
| `B`, `B_boot` | EC prediction draws and final bootstrap resamples |
| `x_for_aim1` | Reporting row only; simulated x is generated anew for each trial |

Each threshold pair defines a map by taking the smallest M meeting PreP at every
continuation x. An infeasible x retains M=0. Identical maps are deduplicated;
reference screening is a low-cost filter, not final hybrid qualification.

## Read the output

Preparation saves `aim2_plan.rds`, `reference_shortlist.csv` and `plan_summary.csv`.
Preview execution saves per-candidate trial audits and
`preview_candidate_summary.csv`: early positives, Stage 2 ATE positives, total
pi+, conservative MC bounds and enrollment summaries. All requested trials stay
in the denominator; failures/unresolved decisions are not silently discarded.

The two mutually exclusive positive paths are Stage 1 early positive and
continuation followed by a positive Stage 2 ATE test. Calibration checks
`U0<=.05` and `L1>=.80` for reference-scenario program decisions. The Stage 2
nominal level `alpha_star=.05` is a separate quantity. The H1 program probability
includes noncomparative early positives and is not comparative ATE power.

## Earlier package design settings

| Setting | Meaning |
|---|---|
| Experimental `Beta(1,1)` | Stage 1 posterior is Beta(1+x,1+n_S-x) |
| Control `Beta(9,11)` | Reference control planning prior: mean .45, concentration 20 |
| `theta_L=.10` | Distinguishes post-continuation futility from grid infeasibility when M=0 |
| `kappa=.50` | First simultaneous E/CC threshold checkpoint |
| `rho_min=.10` | Minimum CC recruitment fraction and minimum CC mixing share |
| `xi=.50` | Median predictive ESS used as Planning ESS |
| `M` | Stage 2 E enrollment target and control-information target; actual CC is adaptive |

The working Source PS + Normal method remains primary. Priors are defined in
`design_reference_parameters()` in `R/design/design_reference.R` and read from
the installed package. The current runner has no prior override: editing a source
file does not update an installed package or an already frozen plan.

## Formal use of the earlier package workflow

`mode="formal"` retains the original runner's full frozen grid, R=2000/5000,
B=B_boot=1000, explicit independent seed, existing prior RNG registry, source and
winner/readiness checks. Supply all formal inputs explicitly. The generic formal
runner proceeds to validation only after a qualified winner; active server
calibration-only controllers are separate unchanged deployments. Do not repoint
them at this new user tree or replace their package during a run.

Preview outputs cannot become formal evidence by changing labels or increasing a
reported R. Independent validation uses fresh data without reselection; only that
stage can support the formal Table 8 classification. See the
[file map](CORE_CODE_MAP.md) for existing core functions.

For a server job, place the same source/configure/prepare/run calls in your own
job R script and invoke it with `Rscript --vanilla your_job.R` in the allocated
compute session. Set `project` and any private library for that host; keep the
source tree intact. This guide does not submit jobs or update an active deployment.
