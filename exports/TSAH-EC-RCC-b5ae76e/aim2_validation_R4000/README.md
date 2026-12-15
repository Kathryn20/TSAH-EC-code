# Independent validation for Table 7

The December 7 manuscript uses **4,000 complete trials under H0 and 4,000 under H1**.
The [package default](../../../R/simulation/aim2_validation_user.R) and
[formal budget check](../../../R/simulation/production_runtime.R) remain at
5,000 per scenario. Before validation began, the team reduced the validation
budget by 20% to limit computing time. At a fixed probability, the Monte Carlo
standard error increases by a factor of √(5000/4000), about 1.118.

| Item | Historical run |
|---|---|
| Package | `tsahec 0.1.0` from [b5ae76e](https://github.com/Kathryn20/TSAH-EC-code/tree/b5ae76e1d867c6e83cc9a2c3cf78a7e43d68ff51) |
| Amendment | `tsahec_validation_budget_amendment_v2`, applied before any validation trial |
| Amendment signature | `35765dda4719d4aaf9a9d59f8989b583` |
| Launcher | `aim2-validation-R4000-b5ae76e-rccfix2` |
| Validation plan signature | `53ddab642476c4c1b106d600f9422058` |
| Fixed mapping | `candidate-2d3d32b16232d272`, with M(42) = 155 |
| Master seed | `2026111787` |
| Planning draws and bootstrap replicates | 1,000 each |
| RCC environment | R 4.5.2 on x86_64 Linux, brglm2 1.1.1, detectseparation 0.4.0, jsonlite 2.0.0 |

[version.json](version.json) records the original source commit, selected fields
from the amendment, input fingerprints and run identifiers. Its `manuscript_commit`
field identifies the parameter profile recorded at calibration. The source commit
identifies the R code. This branch documents the run after completion.

## Check the archive and saved results

Run these commands from this directory. The first needs only Python 3.9+.
The next two read the original review folder shared separately. The R check uses
`jsonlite` and base R packages. None of these checks starts a simulation.

```sh
python3 check_archive.py
review="/path/to/validation_R4000_review.kOzeDK"
python3 check_archive.py --review "$review"
Rscript --vanilla check_results.R "$review"
```

Keep the original file names and bytes in the review folder. The checks use

- `budget_amendment.R`, `budget_amendment.rds`, `budget_amendment.json`,
  `preflight.json` and `requested_tasks.csv` at the top level
- `configure.R`, `validation_job.R`, `submit_validation.sbatch` and
  `launch_configuration.json` in `launcher/`
- `validation_plan.json`, `validation_status.json`, `classification.json`,
  `trial_records.csv` and `summary_groups.csv` in `workflow/`

The Python check verifies the archived hashes and compares the 38 fingerprints
recorded in the validation plan with the version record. It also checks
`validation_plan.rds` if present. The `review_copy_sha256` values were calculated
from the downloaded review files when preparing this archive.

The R check matches all 8,000 requested tasks with the completed records and
recalculates the two positive-decision counts, overall rates, exact two-sided
95% Clopper–Pearson bounds and mean new enrollment. Both positive paths use
all 4,000 trials per scenario as the denominator. The randomized-only reference
counts Stage 1 enrollment plus 2M whenever Stage 2 starts. Savings are one minus
the ratio of the two mean enrollments. The final classification uses the upper
bound under H0 (at most 0.05) and the lower bound under H1 (at least 0.80).

The preflight and launcher files describe the period before execution. Their
zero counts are expected. Use `workflow/validation_status.json` and
`workflow/classification.json` for the completed run.

## How the run was prepared

1. The [amendment adapter](aim2-validation-R4000-b5ae76e-rccfix2/budget_amendment.R)
   checks the original package and the selected calibration evidence. It applies
   the amended budget in a private R environment. The calibrated rule, outcome
   model, statistical tests and Monte Carlo thresholds stayed fixed. The search
   for an earlier 5,000-trial plan recorded `not_found`. Preparation used the
   frozen calibration evidence directly.
2. [Preparation](aim2-validation-R4000-b5ae76e-rccfix2/prepare.R.in) used the
   [registry builder](aim2-calibration-b5ae76e-rccfix1/build_rng_registry.R) from
   the calibration deployment. An earlier preparation with seed `2026111786`
   stopped before validation. Its 88,000 stream reservations remained excluded.
   The rccfix2 adapter normalizes row names added when joining the H0 and H1
   schedules. It preserves the values, types and ordering of the schedule.
3. The [finalizer](aim2-validation-R4000-b5ae76e-finalize/finalize_prepare.R)
   completed missing metadata from the already saved plan after a memory error.
   It checks the specific plan signature and leaves the plan intact. Preflight
   verified 88,000 component states and zero overlap with prior reservations.
4. [Configuration](aim2-validation-R4000-b5ae76e-rccfix2/configure.R) generated
   the [Slurm script](launcher/submit_validation.sbatch.in) for one worker.
   [Submission](submit_prepared_validation.sh.in) and
   [execution](aim2-validation-R4000-b5ae76e-rccfix2/validation_job.R) have separate
   checks to prevent duplicate jobs and conflicting writes.

## Source integrity and scope

[sources.csv](sources.csv) lists the 17 archived source and test files.
The six `.in` files replace the private home directory with `@RCC_HOME@`.
With `--review`, the checker restores that prefix in memory and verifies the
original hashes. The submission example and generated batch script document
the historical job. Keep both outside an active queue.

For the six synthetic engineering tests, use `python3 check_archive.py --tests`
with Bash, `/usr/bin/shasum`, Rscript and the original b5ae76e installation of
`tsahec` on the R library path. The checker prepares temporary test copies,
redirects fixture paths, extracts the partition check and supplies a local
SHA-256 command. Test fixtures exercise budget enforcement, reservation handling,
batch integrity, launcher checks, finalization and shell guards without trial
generation or Slurm submission.

The public files support code review and verification of the separately shared
outputs. Executing the historical workflow also requires the pinned installation,
original RCC paths and manifests, calibration evidence, frozen design, prior
RNG registry, failed-preparation records and sealed plan. The authoritative
amendment is the original RDS. The JSON projection here is for review only.
Both check scripts were added for this archive after the run.
