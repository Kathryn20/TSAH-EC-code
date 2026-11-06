# Shared implementation

Ordinary users start with `../user/simulation_aim1.R` or
`../user/simulation_aim2.R`; see the [short guide](../user/README.md).

- `design/`: D1–D6 statistical and operational rules shared by both aims.
- `simulation/`: data generation, Aim 1 packets, complete trials, batches, summaries and audit.
- `calibration/`: candidate rules, reference screening, hybrid evidence and selection.
- `validation/`: frozen-rule handoff and independent validation.
- `reporting/`: saved-record Table 8 export.
- `common/`: shared contracts and infrastructure.
- `workflows/`: thin user controllers; no duplicated statistical rules.

Core loaders and paths are preserved. `load_design.R` loads no DGP/controller;
`load_trial_runtime.R` provides the clean complete-trial runtime. `load_aim1.R`
provides the fixed-input four-method engine. Production-capable loaders remain
`load_calibration.R` and `load_validation.R`; loading them does not establish
readiness or execute trials. Other loaders preserve explicit historical/debug
and pilot workflows.

See the [core-function map](../docs/code_usage/CORE_CODE_MAP.md) before reading
individual files. `source_manifest.R` declares fingerprint coverage. Historical
fingerprints are not translated to new paths, and prototype-named shared kernels
remain active implementations.
