# 1110 manuscript / core design / Aim 2 audit

Read [the final review](../../../docs/code_review/MANUSCRIPT_CODE_AUDIT_1110_ZH.md) first.
The module notes record findings as discovered; final disposition is in that review.

- `source_basis.json`: supplied PDF hash, remote Overleaf commit and initial GitHub version.
- `parameter_alignment.csv`: current parameter and method contracts.
- `function_inventory.csv`: 43 files / 237 top-level core and Aim 2 functions.
- `conditional_call_resolution.csv`: explicitly loaded fixture/debug dependencies.
- `before/`: original edited files, including preexisting local differences.
- `loader_checks/`: fresh-process, no-RNG/data import evidence.
- `saved_table8_regression/`: read-only old-record export, not a new formal result.
- `test_*.log`: final scoped test evidence; initial stale-assertion logs retained separately.
- `verification.json`, `SHA256SUMS.csv`: final execution boundaries and file checks.

No complete random trial, current full40-pair search, formal calibration or formal
validation was run. Component tests do use finite synthetic data and local model
fits/prediction/bootstrap; unit records and private dispatch doubles are not
formal evidence. The package was not rebuilt and no server deployment changed.
