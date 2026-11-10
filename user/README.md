# Start here

Choose one entry and follow **configure → prepare → run**.

| Workflow | Entry file | Inputs | Main outputs |
|---|---|---|---|
| Aim 1: fixed-input four-method comparison | `simulation_aim1.R` | x, M, n_H, scenario, lambda, R, B, B_boot | Method records, task status and complete audit |
| Aim 2: n_S=70 calibration readiness | `aim2_calibration_n70.R` | New review directory, prespecified seed, existing RNG registry directory | Manuscript configuration and formal-run readiness report |
| Aim 2: n_S=70 exact reference search | `aim2_reference_n70.R` | New output directory and the versioned manuscript settings | PreP bank, floor search, complete M(x) maps and reference enrollment |
| Aim 2: earlier installed-package trial workflow | `simulation_aim2.R` | Stage 1 rules, M grid, eta/theta_U and budgets | Candidate M(x) maps, two positive-decision contributions, pi+, MC bounds and enrollment summaries |

- [Aim 1 user manual](../docs/code_usage/AIM1_USER_MANUAL_EN.md)
- [Aim 2 n_S=70 calibration configuration and readiness](../docs/code_usage/AIM2_N70_CALIBRATION_USER_MANUAL_EN.md)
- [Aim 2 user manual](../docs/code_usage/AIM2_PACKAGE_USER_MANUAL_EN.md)
- [Core functions and source files](../docs/code_usage/CORE_CODE_MAP.md)

## Local and server use

Use the same source tree on a local computer or server. Preserve its directory
structure when transferring it. Do not copy individual R files into an installed
package. Set the source root, a separate output directory and prespecified random
streams for the execution host. Prepare a new plan there; retain the original
fingerprints of plans created elsewhere. Keep active server deployments unchanged.

`source()` defines the user interfaces only. `prepare_*_user()` checks inputs and
saves a plan; Aim 2 also computes exact planning/reference quantities.
`run_*_user()` generates patients and executes the applicable analyses.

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
