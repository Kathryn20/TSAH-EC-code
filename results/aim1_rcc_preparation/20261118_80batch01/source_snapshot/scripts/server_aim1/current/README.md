# Aim 1: current RCC entry

Use [the Aim 1 RCC manual](../../../docs/code_usage/AIM1_RCC_EN.md).

| File | Purpose |
|---|---|
| `aim1_config.R` | One input configuration for all 80 batches |
| `run_aim1.R` | `preview`, `prepare`, `run ID`, `status`, `collect` |
| `run_aim1.sbatch` | Array slots 1--80, at most 10 concurrent slots |
| `collect_aim1.sbatch` | Collect complete results and export Tables 3--7 |

This entry reuses the accepted b5ae76e package. It does not install or modify
Aim 2. A passing independent Validation is required before formal preparation.
The supplied expected `M=155` must match that Validation's frozen `M(42)`.
The older scripts outside `current/` are historical entries, not this launcher.
