# TSAH-EC

Two simulation workflows share one design engine:

| Workflow | User entry | What it evaluates |
|---|---|---|
| Aim 1 | [`user/simulation_aim1.R`](user/simulation_aim1.R) | Four Stage 2 methods at fixed `x=42` and the validated Aim 2 target `M(42)` |
| Aim 2: Calibration | [`user/aim2_calibration.R`](user/aim2_calibration.R) | Candidate `M(x)` maps, complete hybrid evaluation and rule selection |
| Aim 2: Independent validation | [`user/aim2_validation.R`](user/aim2_validation.R) | Fresh trials under the selected frozen rule |

Start with the [short user guide](user/README.md). The entries follow
**configure → prepare → run**. Sourcing an entry only defines functions.
The same source directory works locally and on a server; use separate output
paths and registered random streams. Existing server deployments are unchanged.

The [Aim 1 manual](docs/code_usage/AIM1_USER_MANUAL_EN.md) covers the validated
rule handoff, prespecified sensitivities and Tables 3–7.

## December 7 manuscript · independent validation

The package default is 5,000 trials per scenario. For Table 7, a prospective
[budget amendment and RCC workflow](exports/TSAH-EC-RCC-b5ae76e/aim2_validation_R4000/README.md)
set the budget to 4,000 under H0 and 4,000 under H1 before validation began.
The archive includes checks for the source files and the separately shared results.

## Code map

| Directory | Responsibility |
|---|---|
| `user/` | Current Aim 1, Calibration and Validation entries |
| `R/design/` | Stage 1 gate, target-size planning, EC planning, recruitment, lock/top-up, final ATE |
| `R/simulation/` | Data generation, Stage 2 adapters, Aim 1/complete-trial execution and user controllers |
| `R/calibration/` | Candidate maps, reference screening, hybrid evidence and selection |
| `R/validation/` | Frozen-rule checks, independent execution and classification |
| `R/common/` | Shared contracts, random streams and numerical/error handling |
| `results/` | Immutable historical audits and delivery evidence |

Use the [core-function map](docs/code_usage/CORE_CODE_MAP.md) when reviewing an
implementation. Public function names and loader entry paths are retained;
implementation files are now grouped by responsibility. See the
[migration table](docs/code_usage/CODE_MIGRATION_20261106.md).

