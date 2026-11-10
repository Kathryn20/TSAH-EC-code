# Start here

Choose one entry and follow **configure → prepare → run**.

| Workflow | Entry file | Inputs | Main outputs |
|---|---|---|---|
| Aim 1: fixed-input four-method comparison | `simulation_aim1.R` | x, M, n_H, scenario, lambda, R, B, B_boot | Method records, task status and complete audit |
| Aim 2: local Calibration | `aim2_calibration.R` | Stage 1, priors, M/eta/theta_U grid, historical data, debug budget, seed and output | Complete candidate maps, H0/H1 hybrid summaries, MC bounds and local selection |
| Aim 2: exact reference search | `aim2_reference.R` | New output directory and the versioned manuscript settings | PreP bank, floor search, complete M(x) maps and reference enrollment |
| Aim 2: earlier installed-package trial workflow | `simulation_aim2.R` | Stage 1 rules, M grid, eta/theta_U and budgets | Candidate M(x) maps, two positive-decision contributions, pi+, MC bounds and enrollment summaries |

- [Aim 1 user manual](../docs/code_usage/AIM1_USER_MANUAL_EN.md)
- [Aim 2 user manual — Calibration and Independent validation](../docs/code_usage/AIM2_PACKAGE_USER_MANUAL_EN.md)
- [Core functions and source files](../docs/code_usage/CORE_CODE_MAP.md)

## Use in RStudio

Open the project root in RStudio and load the appropriate entry from `user/`.
Keep the `user/`, `R/` and `scripts/` folders together. Choose a new output
directory and a prespecified seed for each new task.

`source()` defines the user interfaces. `run_aim2_reference()` performs the
deterministic reference search. Aim 1 uses `prepare_aim1_user()` and
`run_aim1_user()`. Local Calibration uses `prepare_aim2_calibration()` and
`run_aim2_calibration()`, followed by `read_aim2_calibration()` for saved results.

## Code responsibilities

`R/design/` contains trial rules and analysis methods, including predictive draws,
randomization and bootstrap. `R/simulation/` contains virtual-patient generation,
Stage 2 and complete-trial execution, and user controllers.

Both user entries load interface definitions without automatically running tests
or pilots. Follow the function map when reviewing the implementation; routine
users do not need the development files, tests or historical audits.

## Current scope

The small examples are debug/preview runs. Aim 1 uses a supplied M, which is not a
formally calibrated target. Aim 2 preview performs no independent validation.
Aim 1 does not yet export the final manuscript Tables 3–7 automatically.

The [package API plan](../docs/code_usage/PACKAGE_API_PLAN.md) describes the modules
and public functions for a future R package build. The source refactor did not
rebuild or install the package; existing ZIPs and package archives retain their
original versions.
