# Core implementation

Users start with the Aim 1, Calibration or Validation entry in
[user/](../user/README.md). Core functions
are maintained once and grouped by responsibility.

| Directory | Responsibility |
|---|---|
| `design/` | Trial decisions, EC prediction/screening/ESS, allocation/checkpoint/lock/top-up and ATE/bootstrap rules |
| `simulation/` | DGP, synthetic review adapters, candidate consumption, Stage 2/complete trials, repeated runs, records/audit and source-side user controllers |
| `calibration/` | Candidate/reference screening, complete-hybrid evidence and rule selection |
| `validation/` | Frozen-rule checks, independent runs and classification |
| `reporting/` | Table exports from saved records |
| `common/` | Shared counts, dependencies, RNG, audit/error infrastructure |

Random predictive draws, randomization and bootstrap are design methods. Generating
virtual patient X/Y and driving those patients through the protocol is simulation.
DGP outcome truth and synthetic EC review are never supplied by the design loader.

`load_design.R` loads only rules/analysis and legacy-compatible input contracts.
`load_trial_runtime.R` adds the complete-trial simulation definitions.
`load_aim1.R` adds shared fixed-input data and the four-method adapters.
`load_calibration.R` and `load_validation.R` add their outer controllers; validation
does not load candidate search. Imports do not execute patients, tests or pilots.

`source_manifest.R` declares engine and future-package scopes. `package` includes
the production engine, Aim 1 engine and Table 8; it excludes source-side user
controllers and development files. `all` is a maintenance inventory, not a user
loader or package scope. Old basenames resolve explicitly for compatible source
loaders; saved historical plan fingerprints remain unchanged and stale plans stop.

See the [function map](../docs/code_usage/CORE_CODE_MAP.md),
[migration](../docs/code_usage/CODE_MIGRATION_20261106.md) and
[future package API](../docs/code_usage/PACKAGE_API_PLAN.md).
