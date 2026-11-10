# Aim 2 calibration configuration and readiness

Entry and function names describe their tasks. Sample sizes, priors and search
ranges are recorded in the configuration. The examples use the reviewed
manuscript settings.

This guide reviews Sections 7.1 and 7.3 and Supplement S2 at [Overleaf](https://www.overleaf.com/project/6a31e0df97c5bf29b22afaf8) commit
`1ee44925f8d6cf410d804836fca58b1fac3d81d8`. The available entry saves the
reviewed configuration and a readiness report. Formal calibration for this
profile is pending.

## Configure and review in RStudio

Open the source project root and paste the following. The review requires no
package installation.

```r
source("user/aim2_calibration.R")

cfg <- aim2_calibration_config(
  output_dir = "~/tsahec_runs/aim2_review01",
  calibration_seed = 202611101L,  # Example. Replace with your prespecified seed.
  rng_registry_dir = "~/tsahec_runs/prior_rng"
)

review <- review_aim2_calibration(cfg)
review$readiness
```

Use a new review output directory and an existing directory for prior local and
server RNG schedules. The review records the seed and registry path. Stream
allocation and overlap checks are deferred to formal preparation.
`configuration.csv` lists all settings, `readiness.csv` explains the blockers,
and `review$ready_for_formal_calibration` is `FALSE` for this version.

## Settings carried by the configuration

| Group | Values and role |
|---|---|
| Stage 1 and response scenarios | `n_S=70`, stop for futility at `x<=20`, early positive at `x>=50`, and plan Stage 2 at `x=21:49`. Under H0, E and C both have risk `.45`. Under H1, E has risk `.60` and C has risk `.45`. |
| Planning priors | Experimental `Beta(1,1)` and control `Beta(4.5,5.5)`. `eta` is the posterior-superiority threshold inside PreP. `theta_U` is the PreP threshold for selecting the smallest feasible M. `theta_L=.10` classifies zero entries. |
| Exploratory reference search | `eta=(90:99)/100`, `theta_U=c(.50,.80)`, and `M=L:200` for each `L=100:200`. Each of the 2,020 combinations gives a full mapping, including any `M=0` rows. Exploratory reference targets are `.05/.80`. |
| Formal reference shortlisting | Exact binomial reference thresholds `.10/.80`. Deduplicate by complete mapping, then advance at most three based on H1 reference enrollment and the Supplement S2 tie-breaks. The formal candidate universe must be frozen prospectively. |
| Complete hybrid design | `n_H=300` regardless of M, moderate overlap `lambda=.50`, stable trial baselines, no historical outcome shift, support screening, working six-main-effect Source PS, and Normal prediction. `kappa=.50` determines the reassessment landmark, `xi=.50` gives median planning ESS, `rho_min=.10` sets the minimum CC fraction, and `M` caps CC enrollment. The Stage 2 test uses one-sided `alpha_star=.05`. |
| Hybrid calibration | `R=2000` complete trials per rule per H0/H1 scenario, `B=1000` planning draws, and `B_boot=1000` bootstrap resamples. Acceptance requires conservative one-sided 97.5% Clopper–Pearson bounds `U0<=.05` and `L1>=.80`, plus evaluable enrollment for ranking. |
| Independent validation | A separate run with `R=5000` per scenario, `B=B_boot=1000`, a separate prespecified seed, fresh samples, and one frozen winner. Table 8 reports this phase. |

For each calibration trial, the generated Stage 1 responses determine `x`.
Stage 1 stops and `M(x)=0` paths remain in the denominator. An `M(x)>0` path
executes EC planning, Stage 2 recruitment, reassessment, EC lock, CC top-up,
and final ATE analysis. The overall positive decision combines the mutually
exclusive Stage 1 early-positive and Stage 2 comparative-positive paths.

Aim 1 uses `x=42` as a fixed reporting lookup. Its primary M comes from a passing
independently validated rule with `M(42)>0`. The exploratory `M(42)=155` is
available for previews.

## Entry audit and execution boundary

| Step | Implementation | Reviewed status |
|---|---|---|
| Exact reference search | [`run_aim2_reference()`](../../user/aim2_reference.R) | Runnable deterministic search. Its outputs are reference results. |
| Prepare the shortlist | [`prepare_calibration_candidates()`](../../R/calibration/calibration_candidates.R) | Production contract binds one M grid to every pair of thresholds. A cross-floor formal search needs its own versioned candidate and preparation contract. |
| Prepare and run complete hybrid calibration | [`prepare_hybrid_calibration()` and `run_hybrid_calibration()`](../../R/calibration/calibration_production.R) | The [production profile](../../R/simulation/production_runtime.R) qualifies the earlier manuscript, including `n_S=68`, `Beta(9,11)` and `n_H=230`. The [single-trial engine](../../R/simulation/simulate_complete_trial.R) already takes a full map and a scenario. |
| Rank and freeze | [`assess_hybrid_candidates()` and `select_hybrid_rule()`](../../R/calibration/calibration_selection.R), then [`freeze_calibration_winner()`](../../R/calibration/calibration_handoff.R) | The existing evidence adapter checks the full search and records. An exploratory reference row provides no formal calibration evidence. |
| Validate and report | [`run_independent_validation()`](../../R/validation/validation_entry.R) and [`export_table8()`](../../R/reporting/table8_export.R) | Run validation on the matching frozen winner. Use the output to report positive paths, MC bounds, enrollment and savings, unresolved decisions, and the joint classification. |

Before a new formal run, specify whether the eligible candidate universe uses
one fixed M grid or a prespecified family of floors. Then version its production
preparation, pass `n_H=300` explicitly to both scenarios, and verify the
calibration-to-validation handoff with the matched profile and source tree.
The production preparation takes a sealed candidate shortlist, a fixed design
specification, explicit H0 and H1 scenarios, the per-scenario `R/B/B_boot` budget,
a calibration ID, a master seed, source fingerprints and prior RNG schedules.
Execution takes the sealed plan and a dedicated output directory. Server worker
counts and Slurm resources are deployment settings.

An empty reference shortlist ends screening. If no hybrid candidate qualifies,
the calibration output records no admissible design. If one qualifies and is
selected, freeze the full `M(x)` mapping and run independent validation separately.
The [earlier installed-package workflow](AIM2_PACKAGE_USER_MANUAL_EN.md) remains
available for its original specification.
