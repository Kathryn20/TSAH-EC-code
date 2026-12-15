# Supplementary RCC entry

The unified configuration is `supplementary_config.R`. The seven default seeds
`2026112491:2026112497` are prespecified for this deployment and are not reserved
until genuine preparation passes all original validation and RNG checks. Optional
`TSAHEC_SUPPLEMENTARY_SEEDS` supplies seven comma-separated seeds in the listed
setting order before preparation. The output root must be new.

| File | Purpose |
|---|---|
| `run_supplementary.R` | `preview`, `prepare`, `run BATCH_ID`, `status`, `collect` |
| `preflight_on_rcc.sh` | Read-only hashes/runtime check and 120-row preview |
| `submit_supplementary.sh` | Explicit `check`, `prepare`, `submit`, `status` commands |
| `prepare_supplementary.sbatch` | One 32 GiB/two-hour compute-node preparation |
| `run_supplementary.sbatch` | Array 1–120, at most 10 simultaneous slots |
| `collect_supplementary.sbatch` | Complete-result verification and S2–S5 export |
| `runtime_environment.R` / `common.sh` | Reuse the original validation executable/library and accepted package |

After upload and archive verification, run only the read-only check first:

```bash
cd /example/rcc/TSAH-EC-supplementary
bash scripts/server_supplementary/submit_supplementary.sh check
```

When preparation is explicitly intended:

```bash
bash scripts/server_supplementary/submit_supplementary.sh prepare
```

Wait for the prepare job and inspect its saved profile and task/RNG manifest.
The subsequent array/collector command is:

```bash
bash scripts/server_supplementary/submit_supplementary.sh submit
```

`submit` stores the exact commands, Slurm files, configuration, checksums and Job
IDs. Collection depends on successful completion of the entire array. `status`
reads saved progress and scheduler accounting without restarting anything.
If an interrupted slot needs recovery, keep its original plan, task IDs,
streams and shared-conduct cache. Review its error before a targeted resubmission;
then inspect the collector dependency. A new seed is not a resume mechanism.

The runtime helper first reads `launcher/launch_configuration.json` from the
original R4000 validation review. It then executes its saved Rscript and exact
`R_LIBS_USER`, verifies canonical executable identity and package source commit,
and never installs or edits that library. If the bootstrap R cannot find
`jsonlite`, provide `TSAHEC_SUPPLEMENTARY_BOOTSTRAP_LIBRARY` containing the
accepted library paths. The full authority checks remain in the R controller.
