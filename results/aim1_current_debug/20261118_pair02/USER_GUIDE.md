# Current-profile Aim 1 debug

This entry runs one fixed-input packet under H0 and one under H1, with four
paired methods per packet. It uses the existing installed `tsahec` engine from
commit `b5ae76e1d867c6e83cc9a2c3cf78a7e43d68ff51` in a private adapter scope.
It does not edit the installation or affect an RCC Aim 2 job.

| Input | This debug profile |
|---|---|
| Stage 1 baselines / supplied responders | `n_S=70`, `x=42` |
| Stage 1 boundary annotations | `r_L=20`, `r_U=50` |
| Historical candidates | `n_H=300` |
| Supplied Stage 2 target | `M=155`, provisional and not independently validated |
| Overlap | moderate, `lambda=.50` |
| Scenarios | H0: `.45/.45`; H1: `.60/.45` experimental/control response risks |
| Replications | one packet per scenario |
| Methods | Support, Matching, Planning-only, randomized-only RCT |
| Prediction / analysis draws | `B=B_boot=1000` |
| Primary method | working Source PS and Normal prediction |
| Recruitment controls | `kappa=.50`, `rho_min=.10`, `xi=.50`, CC cap `M` |
| Inference | 95% Wald CI; one-sided nominal level `.05` |

`x` and `M` are supplied fixed inputs. Stage 1 baselines are unconditional;
no Stage 1 outcomes, gate, PreP search or target-map lookup is run. Priors do
not select this supplied `M`. This debug does not estimate full-design q0/q1,
positive-decision probabilities, Type I error, power, bias or coverage.

## Run from an R session

Use the existing accepted package library and the project checkout as the
working directory. Define a new `output_dir`, a prespecified unused integer
`seed`, and `prior_csv` containing the applicable RNG schedule CSV paths.

```r
source("user/aim1_debug.R")
cfg <- aim1_debug_config(
  output_dir = output_dir,
  master_seed = seed,
  prior_rng_schedule_files = prior_csv
)
result <- run_aim1_debug(cfg)
result$method_records
result$checks
```

The fixed dimensions and budget are deliberately restricted to this engineering
test. `aim1_debug_config()` declares inputs without generating patients.
`run_aim1_debug()` prepares the signed debug plan, invokes the existing
`run_aim1_replicate()` twice, retains the original full audits and verifies the
saved results. An existing plan/output is preserved rather than silently rerun.
Software errors stop with the original replicate failure snapshot.

## Sharing and outputs

Within a scenario packet, the methods share the Stage 1, historical and candidate
trial baselines. Matching reuses Support's exact captured Normal score bank.
Planning-only reuses Support's forecast and complete initial allocation. All
conduct and EC locks finish before outcomes are opened. The same patient ID and
arm reuse the same outcome probability, uniform and Y; arm changes use the
corresponding arm-specific outcome. Each method has its own bootstrap streams.
H0 and H1 have separate packets and component states in this primary debug.

The output root contains `user_plan.rds`, `rng_schedule.csv`, `task_status.csv`,
eight rows in `method_records.csv`, `invariant_checks.csv`,
`outcome_pairing_checks.csv` and `debug_status.json`. Each scenario directory
contains its original `shared_packet.rds`, `replicate.rds`, baseline CSVs,
planning draws, method audits, locked IDs, outcome-pairing records and artifact
manifest. Method `result.rds` files retain final fits, weights, all attempted
bootstrap draws and bootstrap index lists, including repeated observations.

The optional command-line preparation script
`scripts/run/run_aim1_current_debug.R` also records local schedule fingerprints
and reconstructs metadata-only reservations for the known current RCC seeds.
Its `rng_coverage.json` states which sources were actually checked; it must not
be interpreted as direct access to all remote RCC history. Prepare a new task
with the full applicable RCC registry when deploying there.

All results remain `test_only=TRUE`, `M_source="supplied_debug"` and validation
`not_performed`. Formal Aim 1 continues to require a passing independent
validation handoff and reads the frozen rule's M(42). This adapter accepts no
formal handoff and changes no formal qualification checks.
