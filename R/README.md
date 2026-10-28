# Main implementation

- `design/`: D1–D6 statistical and operational rules.
- `simulation/`: data generation, complete trial, repetitions, summaries, audit/replay.
- `calibration/`: candidate rules, reference screening, hybrid evidence and selection.
- `validation/`: frozen-rule handoff and independent validation.
- `common/`: shared contracts and infrastructure.

Start from `load_design.R` or the clean `load_trial_runtime.R`, sourced from the
repository root. Production-capable loaders are `load_calibration.R` and
`load_validation.R`; loading them does not establish readiness or execute trials.
Other preserved loaders explicitly opt into historical/debug/pilot workflows.

See the [current guide](../docs/CODE_LAYOUT_GUIDE_ZH.md) and
[function index](../docs/code_review/CURRENT_FUNCTION_INDEX_ZH.md).
`source_manifest.R` declares source coverage; historical fingerprints are never
translated to the new layout.
