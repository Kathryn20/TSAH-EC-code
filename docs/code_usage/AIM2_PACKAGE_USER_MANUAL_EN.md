# Simulation Aim 2

Open the project root in RStudio. Aim 2 has two steps. **Calibration selects
and freezes one complete M(x) rule. Independent validation evaluates that
rule using fresh trials.**

The current manuscript profile has a working exact reference search and a
configuration review. Its full hybrid calibration adapter is pending; the
production engine still qualifies the earlier profile.

## 1. Calibration

**Inputs**

| Input group | Reviewed settings |
|---|---|
| Stage 1 | `n_S=70`, `r_L=20`, `r_U=50` |
| Reference scenarios | H0 E/C risks `.45/.45`; H1 `.60/.45` |
| Planning priors | Experimental `Beta(1,1)`, control `Beta(4.5,5.5)` |
| Exploratory search | `eta=(90:99)/100`, `theta_U=c(.50,.80)`, `M=L:200` for `L=100:200`, `theta_L=.10` |
| Hybrid design | `n_H=300`, `lambda=.50`, working Source PS + Normal prediction, support screening, `kappa=.50`, `rho_min=.10`, `xi=.50`, CC cap `M`, `alpha_star=.05` |
| Calibration budget | `R=2000` per candidate per H0/H1, `B=B_boot=1000` |
| Local run inputs | New output directory, prespecified calibration seed, existing directory of prior RNG schedules |

**Current local operation**

```r
source("user/aim2_calibration.R")

cfg <- aim2_calibration_config(
  output_dir = "~/tsahec_runs/aim2_review01",
  calibration_seed = 202611101L,  # Replace with your prespecified seed.
  rng_registry_dir = "~/tsahec_runs/prior_rng"
)

review <- review_aim2_calibration(cfg)
review$readiness
```

This call writes `configuration.csv` and `readiness.csv`. It records the seed
and registry path; stream allocation and overlap checks belong to formal
preparation. `ready_for_formal_calibration` is currently `FALSE`.

For the available exact reference calculation, use a separate new directory.

```r
source("user/aim2_reference.R")
reference_dir <- path.expand("~/tsahec_runs/aim2_reference01")
run_aim2_reference(reference_dir)
read.csv(file.path(reference_dir, "first_pass_by_pair.csv"))
```

**Complete calibration workflow**

Generate full M(x) maps, retain all continuation x and M=0 rows, deduplicate,
and reference-screen the candidates. The exploratory check uses `.05/.80`;
formal reference shortlisting uses `.10/.80` and advances at most three maps.
Freeze the formal candidate universe before hybrid evaluation.

For each shortlisted map, run H0/H1 complete trials. Each trial generates
Stage 1 baselines and outcomes, applies the gate, queries its realized x, and
executes Stage 2 when M(x)>0. Summarize both positive paths, their total pi+,
MC bounds and enrollment. Accept a candidate when `U0<=.05` and `L1>=.80`.
Among qualifying candidates with evaluable enrollment, select the smallest
H1 mean enrollment. Ties favor higher H1 pi+, smaller maximum M, smaller mean
M including zeros, and then ascending eta and theta_U.

**Outputs**

The exact reference run saves PreP and reference tables, complete mappings,
and floor-search results. Completed hybrid calibration produces
`candidate_assessments.csv`, `ranking.csv`, `selection.json`,
`calibration_evidence.rds` and `trial_records.csv`. A qualified selection
supports freezing the winner. With no admissible design, the selected ID is null.
The current reference/review calls produce no calibration winner.

Core functions are `prepare_calibration_candidates()`,
`prepare_hybrid_calibration()`, `run_hybrid_calibration()` and
`freeze_calibration_winner()`.

## 2. Independent validation

**Inputs**

Use the selected rule's calibration evidence and matching frozen design,
`R=5000` per H0/H1 scenario, a separate prespecified seed, prior RNG schedules,
and a new output directory. `B=B_boot=1000` and all design/analysis settings
are inherited from the evaluated frozen implementation.

**Operation**

Check the winner and frozen rule, prepare an independent validation plan,
and run fresh H0/H1 complete trials. The existing functions are
`make_independent_validation_plan()` and `run_independent_validation()`.
Preparation requires matching formal calibration evidence. For the current
profile, this step awaits a qualified calibration winner.

**Outputs**

Read `trial_records.csv`, `classification.json`, `validation_status.json`
and the scenario summaries. The joint result is `passing`, `failing`,
`inconclusive` or `incomplete_execution`. Passing requires `U0<=.05` and
`L1>=.80` using the conservative Clopper–Pearson bounds.

Use `export_table8()` to report the two positive contributions, pi+ and MCSE,
enrollment, RCT enrollment savings, unresolved proportion and joint validation
classification. After passing validation, a positive M(42) supplies the primary
fixed input for Aim 1.
