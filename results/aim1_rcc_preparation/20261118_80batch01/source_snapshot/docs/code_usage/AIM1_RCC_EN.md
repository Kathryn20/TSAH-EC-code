# Aim 1: fixed-input comparisons on RCC

Aim 1 evaluates Stage 2 at `n_S=70`, supplied `x=42`, `n_H=300` and a common
target `M`. The expected target is currently `155`. Formal preparation reads
the passing Aim 2 Validation and verifies its frozen `M(42)`; the supplied
expectation does not establish eligibility. The accepted b5ae76e package and
the original R4000 Validation amendment are reused without changing Aim 2.

## Inputs and task layout

Edit `scripts/server_aim1/current/aim1_config.R` to inspect the unified inputs.
The profile uses `R=2000` packets per setting/scenario, `B=B_boot=1000`,
working Source PS with Normal prediction, `kappa=.50`, `rho_min=.10`,
`xi=.50`, CC cap `M`, a one-sided `.05` test and primary 95% Wald intervals.
Stage 1 baselines are unconditional; `x` is supplied separately. No Stage 1
outcomes, gate, PreP search or mapping search are performed by Aim 1.

| Slots | Setting | Packets | Methods per packet |
|---|---|---:|---|
| 1--10 / 11--20 | High overlap, H0 / H1 | 2000 each | Four |
| 21--30 / 31--40 | Moderate overlap, H0 / H1 | 2000 each | Four |
| 41--50 / 51--60 | Low overlap, H0 / H1 | 2000 each | Four |
| 61--70 / 71--80 | Moderate mild baseline shift, H0 / H1 | 2000 each | Support, Planning-only |

Each batch has 200 packets. The total is **16000 packets and 56000 method
executions**. Stable moderate rows are reused in Table 7. Other supplementary
sensitivities are outside this 80-batch plan.

The primary plan uses the explicitly supplied master seed; the mild-shift plan
uses master seed plus one. Both seeds and all component states are checked
against the formal handoff and supplied prior schedules. The shift also checks
the entire primary schedule. The two plans are frozen once, not regenerated
with a new seed or replicate numbering in each batch.

Within a packet, methods share baselines, the captured Normal prediction bank
where applicable, and outcomes by patient ID and arm. Bootstrap streams remain
method-specific. H0 and H1 are separate primary packets. This is not the
paired lock-timing sensitivity experiment.

## Preview and prepare

Keep the new source files together in a checkout. Use the already accepted
RCC R library, not a newly installed package or a historical R4.2 library.
Set these paths in the RCC shell; replace the project, library and seed.

```bash
export TSAHEC_AIM1_PROJECT=/absolute/path/to/current/checkout
export R_LIBS_USER=/absolute/path/to/accepted/R-library
export TSAHEC_AIM1_OUTPUT=/gpfs/home/yk20y/tsahec_runs/aim1_n70_x42_M155_R2000_01
export TSAHEC_AIM1_SEED=YOUR_PRESPECIFIED_UNUSED_INTEGER
export TSAHEC_AIM1_VALIDATION_REVIEW=/gpfs/home/yk20y/tsahec_runs/manuscript_grid155_b5ae76e_01/validation_R4000_review.kOzeDK
# Optional: a text file with one applicable prior RNG schedule CSV path per line.
# export TSAHEC_AIM1_PRIOR_LIST=/absolute/path/to/prior_schedule_paths.txt
entry="$TSAHEC_AIM1_PROJECT/scripts/server_aim1/current/run_aim1.R"
/usr/bin/Rscript --vanilla "$entry" preview
```

Preview only displays the 80-row task layout. It does not reserve streams,
generate patients or read a completed Validation as scientific evidence.
The seed placeholder must be replaced with an unused integer before preview
or preparation. Preparation automatically includes the original Validation
review's `rng_registry` schedules, including its earlier/failed-prepare
reservations, and the calibrated/validated rule's own states. Supplied prior
CSVs must contain `rng_state`; use them for additional applicable reservations
created after that registry was frozen. Only these identified sources are checked.

After independent Validation has finished and passed, prepare on a compute
node. This reserves the complete task schedule once; it runs no trials.

```bash
export OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 MKL_NUM_THREADS=1
srun --account=genacc_q --partition=genacc_q --nodes=1 --ntasks=1 \
  --cpus-per-task=1 --mem=32G --time=02:00:00 --propagate=NONE \
  /usr/bin/Rscript --vanilla "$entry" prepare
```

Missing/incomplete/failing/inconclusive Validation, changed evidence or sources,
or a different validated target stops formal preparation. The running
Validation and its frozen package are read-only inputs. The saved R4000
amendment supplies the Validation authority; the old R5000 validator is not
silently substituted.

## Run and resume the same prepared task

The following are future submission commands, not steps to execute while
Validation is still running. The array's `%10` concurrency limit, 16 GiB and
24-hour per-batch request are engineering resource settings, not measured
guarantees. Resource requests may be overridden with `sbatch --mem=... --time=...`
without editing the frozen scripts. Scientific inputs and reserved streams
remain frozen; source edits after preparation are rejected.

```bash
(
  set -euo pipefail
  mkdir -p "$TSAHEC_AIM1_OUTPUT/slurm"
  mkdir "$TSAHEC_AIM1_OUTPUT/submission" # Stops an accidental repeat submission.
  array_job=$(sbatch --parsable \
    --output="$TSAHEC_AIM1_OUTPUT/slurm/aim1-%A_%a.out" \
    --error="$TSAHEC_AIM1_OUTPUT/slurm/aim1-%A_%a.err" \
    "$TSAHEC_AIM1_PROJECT/scripts/server_aim1/current/run_aim1.sbatch")
  array_job=${array_job%%;*}
  printf 'stage\tjob_id\narray\t%s\n' "$array_job" \
    > "$TSAHEC_AIM1_OUTPUT/submission/job_ids.tsv"
  collect_job=$(sbatch --parsable --dependency="afterok:$array_job" \
    --output="$TSAHEC_AIM1_OUTPUT/slurm/collect-%j.out" \
    --error="$TSAHEC_AIM1_OUTPUT/slurm/collect-%j.err" \
    "$TSAHEC_AIM1_PROJECT/scripts/server_aim1/current/collect_aim1.sbatch")
  collect_job=${collect_job%%;*}
  printf 'collect\t%s\n' "$collect_job" \
    >> "$TSAHEC_AIM1_OUTPUT/submission/job_ids.tsv"
  cat "$TSAHEC_AIM1_OUTPUT/submission/job_ids.tsv"
)
```

Inspect `status` before deciding which batches need continuation:

```bash
/usr/bin/Rscript --vanilla "$entry" status
# Example only: resume original slot 7 after inspecting its previous job/error.
# sbatch --array=7 --output="$TSAHEC_AIM1_OUTPUT/slurm/aim1-%A_%a.out" \
#   --error="$TSAHEC_AIM1_OUTPUT/slurm/aim1-%A_%a.err" \
#   "$TSAHEC_AIM1_PROJECT/scripts/server_aim1/current/run_aim1.sbatch"
```

A repeated batch uses its original frozen task IDs and streams. Completed
packets are verified and skipped. A different configuration, plan, runtime or
source cannot be mixed into a continuation. Execution errors are retained
and stop the batch; they are not statistical non-rejections. Do not submit
another worker for an active slot or create a new seed to continue it.

## Outputs and Tables 3--7

Successful packets retain the scalar method rows, identity/hashes, RNG plan,
timing and durable completion status needed for the requested summaries.
Failure diagnostics are retained. This lightweight path does not claim to
retain every successful fit or bootstrap-index audit from the full-debug path.

The collector checks all requested IDs, methods, batch identities, missing or
duplicate rows and failures before exporting. It calls the existing
`summarize_aim1_tables()` / `export_aim1_tables()` arithmetic.

| Output table | Content |
|---|---|
| `table3.csv` | Planning ESS, initial CC and initial E allocation |
| `table4.csv` | Operational/final ESS, forecast MAE/RMSE and shortfall |
| `table5.csv` | CC top-up, final recruitment, savings and lock/checkpoint timing |
| `table6.csv` | Fixed-input rejection, ATE bias/RMSE, 95% CI coverage and availability |
| `table7.csv` | Moderate stable versus mild-shift Support/Planning-only results |

Bias uses the simulated Stage 2 truth. Savings use `2*M-(n_E+n_CC)`, with
RCT reference `2*M=310` when `M=155`. Mild-shift risks and ATE are recomputed
from the retained outcome coefficients. Primary Tables 3--5 currently retain
H0/H1 separately; this launcher does not change that reporting convention.
No data-dependent rule or method selection is performed by Aim 1.

Use the saved `method_records.csv` and `task_status.csv` together. Task status
preserves requested denominators and distinguishes incomplete execution from
known decisions. The original full-debug audit remains a separate inspection
artifact and is never overwritten by these runs.
