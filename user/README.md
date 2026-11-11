# Start here

Choose one entry and follow **configure → prepare → run**.

| Workflow | Entry file | Inputs | Main outputs |
|---|---|---|---|
| Aim 1: fixed-input four-method comparison | `simulation_aim1.R` | x, M, n_H, scenario, lambda, R, B, B_boot | Method records, task status and complete audit |
| Aim 2: Calibration | `aim2_calibration.R` | Stage 1, priors, M/eta/theta_U grid, historical data, budget, seed and output | Complete candidate maps, H0/H1 hybrid summaries, MC bounds and selection; formal evidence and frozen rule when qualified |
| Aim 2: Independent validation | `aim2_validation.R` | Qualified calibration evidence, matching frozen design, validation budget, independent seed and output | Readiness or validation summary, MC bounds, enrollment and classification |

- [Aim 1 user manual](../docs/code_usage/AIM1_USER_MANUAL_EN.md)
- [Aim 2 user manual — Calibration and Independent validation](../docs/code_usage/AIM2_PACKAGE_USER_MANUAL_EN.md)
- [Core functions and source files](../docs/code_usage/CORE_CODE_MAP.md)

## Use in R

Open the project root in RStudio and load the appropriate entry listed above.
Keep the `user/`, `R/` and `scripts/` folders together. Choose a new output
directory and a prespecified seed for each new task.

`source()` defines the user interfaces. Aim 1 uses `prepare_aim1_user()` and
`run_aim1_user()`. Calibration uses `prepare_aim2_calibration()` and
`run_aim2_calibration()`, followed by `read_aim2_calibration()` for saved results.
Its default is `local_debug`; `mode="formal_calibration"` requires the complete
manuscript profile and R2000/B1000/B_boot1000.
Validation uses `prepare_aim2_validation()`, `run_aim2_validation()` and
`read_aim2_validation()`. The main Validation entry checks qualification before
allocating streams. Explicit fixture-debug calls are documented separately.

## Code responsibilities

`R/design/` contains trial rules and analysis methods, including predictive draws,
randomization and bootstrap. `R/simulation/` contains virtual-patient generation,
Stage 2 and complete-trial execution, and user controllers.

These entries load interface definitions without automatically running tests
or pilots. Follow the function map when reviewing the implementation; routine
users do not need the development files, tests or historical audits.
