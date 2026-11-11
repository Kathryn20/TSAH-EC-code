# TSAH-EC

Two simulation workflows share one design engine:

| Workflow | User entry | What it evaluates |
|---|---|---|
| Aim 1 | [`user/simulation_aim1.R`](user/simulation_aim1.R) | Four Stage 2 methods at supplied fixed `x` and `M` |
| Aim 2: Calibration | [`user/aim2_calibration.R`](user/aim2_calibration.R) | Candidate `M(x)` maps, complete hybrid evaluation and rule selection |
| Aim 2: Independent validation | [`user/aim2_validation.R`](user/aim2_validation.R) | Fresh trials under the selected frozen rule |

Start with the [short user guide](user/README.md). The entries follow
**configure → prepare → run**. Sourcing an entry only defines functions.
The same source directory works locally and on a server; use separate output
paths and registered random streams. Existing server deployments are unchanged.

For Aim 1 batch execution, see the [six Slurm entry files and server guide](scripts/server_aim1/README.md).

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

The [package API plan](docs/code_usage/PACKAGE_API_PLAN.md) describes the future
build inventory. Source updates do not rebuild/install the package or update
an active server deployment.

The [1110 manuscript/code audit](docs/code_review/MANUSCRIPT_CODE_AUDIT_1110_ZH.md)
records current parameter/method checks, fixes and execution limits.
