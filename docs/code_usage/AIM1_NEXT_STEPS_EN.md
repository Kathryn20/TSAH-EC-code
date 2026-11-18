# Aim 1: next steps after deployment preview

Current status: the operator reported archive/file checks and the 80-batch
preview passed on RCC. No formal Aim 1 plan or job has been created. Actual
completed passing independent Validation has not yet been reported.

Use the existing fd5d1c6 deployment and accepted b5ae76e package unchanged.
This supplement adds only a preparation Slurm template and known additional
RNG reservations. It does not replace the main deployment or its seven
fingerprinted runtime files.

## Inputs to confirm before formal preparation

| Input | Value / action |
|---|---|
| Project | `/gpfs/home/yk20y/TSAH-EC-aim1-fd5d1c6` |
| Validation review | `/gpfs/home/yk20y/tsahec_runs/manuscript_grid155_b5ae76e_01/validation_R4000_review.kOzeDK` |
| Validation result | Wait for all 8000 records and `passing`; the existing prepare entry recomputes and verifies the original authority |
| Expected profile | n_S=70, x=42, n_H=300, M(42)=155; R=2000 per cell; B=B_boot=1000 |
| Formal seed | Explicit new integer, still to be supplied; the preview placeholder was not a formal seed selection |
| R environment | Exact `R_LIBS_USER` from the original Validation launcher, with the same R/runtime versions |
| Extra RNG input | Use the supplied path list for known local additions; append any other applicable newer schedules |
| Output | New `/gpfs/home/yk20y/tsahec_runs/aim1_n70_x42_M155_R2000_01` |
| Preparation logs | Sibling directory `${TSAHEC_AIM1_OUTPUT}.launch`, outside the output root |

Read the original library setting without executing its launcher:

```bash
grep '^export R_LIBS_USER=' \
  /gpfs/home/yk20y/tsahec_runs/manuscript_grid155_b5ae76e_01/validation_R4000_review.kOzeDK/launcher/submit_validation.sbatch
```

Copy that setting when the task is ready. Do not source the entire Validation
Slurm script. Do not reinstall or replace its package/library.

## Known extra RNG reservations

The original Validation registry is included automatically by the current
Aim 1 prepare code. The supplement contains two unchanged local schedules
created after that registry was frozen:

- 32 component states from the completed two-packet Aim 1 debug.
- 32 additional conservative reservations from its metadata-only contract test.

There are 64 distinct states, copied from existing audit files; this supplement
creates no streams or patients. The contract-test schedule is not a clinical or
Monte Carlo dataset. Both files serve only to reject reuse of known states;
they cannot grant validation eligibility. Their original hashes and origins
are recorded in `prior_rng/PROVENANCE.csv`.

After placing the supplement at `/gpfs/home/yk20y/TSAH-EC-aim1-launch`, its
`EXTRA_PRIOR_SCHEDULES.txt` provides absolute RCC paths. Add any other newer
applicable schedule CSVs to a reviewed path list before prepare. This list is
not a claim of exhaustive coverage of future tasks.

Verify the supplement's outer and inner SHA256 checksums before using it.
Keep its sealed files unchanged. If newer schedules must be added, copy the
path list to a separate reviewed file and set `TSAHEC_AIM1_PRIOR_LIST` to that
copy. The template verifies both this supplement and the main deployment.

## Future preparation submission

These commands are for after Validation finishes and passes. They are not
executed as part of this delivery. Replace the seed/library placeholders.

```bash
export TSAHEC_AIM1_PROJECT=/gpfs/home/yk20y/TSAH-EC-aim1-fd5d1c6
export TSAHEC_AIM1_OUTPUT=/gpfs/home/yk20y/tsahec_runs/aim1_n70_x42_M155_R2000_01
export TSAHEC_AIM1_VALIDATION_REVIEW=/gpfs/home/yk20y/tsahec_runs/manuscript_grid155_b5ae76e_01/validation_R4000_review.kOzeDK
export TSAHEC_AIM1_SEED=YOUR_PRESPECIFIED_UNUSED_INTEGER
export R_LIBS_USER='EXACT_VALUE_FROM_ORIGINAL_VALIDATION_LAUNCHER'
export TSAHEC_AIM1_PRIOR_LIST=/gpfs/home/yk20y/TSAH-EC-aim1-launch/EXTRA_PRIOR_SCHEDULES.txt

(
  set -euo pipefail
  launch="${TSAHEC_AIM1_OUTPUT}.launch"
  test ! -e "$TSAHEC_AIM1_OUTPUT"
  mkdir "$launch" # Refuses an accidental repeated preparation submission.
  prepare_job=$(sbatch --parsable \
    --output="$launch/prepare-%j.out" --error="$launch/prepare-%j.err" \
    /gpfs/home/yk20y/TSAH-EC-aim1-launch/prepare_aim1.sbatch)
  prepare_job=${prepare_job%%;*}
  printf 'stage\tjob_id\nprepare\t%s\n' "$prepare_job" > "$launch/job_ids.tsv"
  cat "$launch/job_ids.tsv"
)
```

Do not create the Aim 1 output root just to store preparation logs: the
existing prepare function requires a new output path. The separate `.launch`
directory avoids that collision. The 32 GiB/two-hour request is an engineering
allocation, not an empirical timing guarantee.

## Check the saved preparation before array submission

Return the prepare job state/exit code and the final preparation log. A
successful prepare must leave `frozen.rds`, `preparation.json`, the two plans,
`batch_schedule.csv`, `requested_tasks.csv` and `rng_schedule.csv`.
Expected layout: 80 batches, 16000 packets, 56000 requested method executions,
and 240000 component states with no duplication. No patients are generated
by prepare. Both plan seeds, source fingerprints and genuine Validation
handoff are checked by the existing engine.

For a read-only post-prepare status check:

```bash
/usr/bin/Rscript --vanilla \
  /gpfs/home/yk20y/TSAH-EC-aim1-fd5d1c6/scripts/server_aim1/current/run_aim1.R \
  status
```

Only after reviewing that result should the existing 80-slot array and its
`afterok` collector be submitted using the main Aim 1 manual. `afterok` alone
is a scheduler condition and never substitutes for statistical `passing`.
No automated Validation-to-Aim1 submission chain is added here.

If preparation or a task fails, preserve its output, reservations and logs
before deciding on recovery. Do not silently reuse a changed task or discard
software failures as statistical non-rejections.
