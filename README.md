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
rule handoff and the original export layout.

## December 7, 2026 manuscript

The three guides below document the runs behind the manuscript and show how
to check the separately shared results without rerunning simulations. The
folder numbers refer to the results package. The original CSV filenames
follow the numbering used when each run was collected.

| Manuscript tables | Guide and code | Results to use |
|---|---|---|
| 3–5 | [Primary Aim 1](scripts/server_aim1/current/) and [reporting](R/reporting/aim1_tables.R) | Folder 01. Combine `table3.csv` and `table4.csv` for Table 3. Use `table5.csv` for Table 4 and `table6.csv` for Table 5. |
| 6 | [Baseline shifts and paired comparisons](docs/table6/README.md) | Folder 01 supplies 0 and 0.4 SD. Folder 02 adds 1 and 2 SD and contains the combined summaries. |
| 7 | [Independent validation and budget amendment](exports/TSAH-EC-RCC-b5ae76e/aim2_validation_R4000/README.md) | Folder 04 contains the complete-trial records and validation decision. |
| S1–S4 | [Seven sensitivity settings, reporting and collection recovery](docs/supplementary/README.md) | Folders 01 and 03. Table S3 uses primary planning data. Table S4 combines the primary lock fraction of 0.50 with 0.30 and 0.70 from the supplementary run. |

The package default remains 5,000 validation trials per scenario. A budget
amendment made before execution set the Table 7 run to 4,000 trials under H0
and 4,000 under H1. The fixed-input results in Tables 3–6 use 2,000 replicates
per setting and scenario. See `manuscript_table_mapping.csv` in the results
package for the row selections and denominators.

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

