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
| `R/validation/` | Frozen-rule checks and independent validation |
| `R/reporting/` | Table 8 export from saved records |
| `R/common/` | Shared contracts, random streams and numerical/error handling |
| `tests/` | Automated local checks; not part of the user runtime |
| `development/` | Debug fixtures, experimental pilots, preflight and archived previews |
| `scripts/` | Maintainer packaging, deployed server controllers and compatibility commands |
| `results/` | Immutable historical audits and delivery evidence |

Use the [core-function map](docs/code_usage/CORE_CODE_MAP.md) when reviewing an
implementation. Existing core paths and compatibility loaders are retained.
Files named `prototype_*` still implement shared production rules; their names
do not indicate disposable examples.

## Current scope

Aim 1 supports the stable-baseline four-method fixed-input workflow, shared
prediction banks and outcomes paired by patient ID plus arm. Its `M` is currently
labelled `supplied_debug`. Formal Aim 2 winner handoff, the shifted-baseline
profile and the final Tables 3–7 exporters remain separate development tasks.

Aim 2 reuses the installed-package runner for preview or qualified formal
calibration/validation. The default user example is a small preview. A preview
or a planning map does not establish admissibility. Formal selection requires
complete hybrid evidence and independent validation uses a frozen selected rule.
Table 8 debug exports remain distinct from formal validation results.

The existing `tsahec 0.1.0` package provides the Aim 2 runtime. Aim 1 currently
loads maintained repository sources; it is not added to that installed package
by copying files into its library. This cleanup does not rebuild/install a package
or update a running server copy.

For development history, see the [previous README](development/history/README_before_user_entries_20261106.md).
