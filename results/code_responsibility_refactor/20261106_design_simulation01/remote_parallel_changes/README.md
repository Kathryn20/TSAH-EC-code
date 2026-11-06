# TSAH-EC

Two simulation workflows share one design engine:

| Workflow | User entry | What it evaluates |
|---|---|---|
| Aim 1 | [`user/simulation_aim1.R`](user/simulation_aim1.R) | Four Stage 2 methods at supplied fixed `x` and `M` |
| Aim 2 | [`user/simulation_aim2.R`](user/simulation_aim2.R) | Complete two-stage trials under candidate `M(x)` rules |

Start with the [short user guide](user/README.md). Both entries follow
**configure → prepare → run**. Sourcing an entry only defines functions.
The same source directory works locally and on a server; use separate output
paths and registered random streams. Existing server deployments are unchanged.

## Code map

| Directory | Responsibility |
|---|---|
| `user/` | The two user entries and copyable examples |
| `R/design/` | Stage 1 gate, target-size planning, EC planning, recruitment, lock/top-up, final ATE |
| `R/simulation/` | Data generation, Aim 1 packet/replicate, complete trials, batches and summaries |
| `R/calibration/` | Candidate maps, reference screening, hybrid evidence and selection |
| `R/common/` | Shared contracts, random streams and numerical/error handling |
| `results/` | Immutable historical audits and delivery evidence |

Use the [core-function map](docs/code_usage/CORE_CODE_MAP.md) when reviewing an
implementation. Existing core paths and compatibility loaders are retained.
