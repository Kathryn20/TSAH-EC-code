# Supplementary RCC execution checklist

Companion to [the run plan](SUPPLEMENTARY_RCC_EN.md). Current state: controller, Slurm scripts and S3/S4 adapters implemented with local acceptance tests. RCC preparation and submission remain explicit later steps.

## Source and input checks

- Pin reviewed scientific source and the new controller revision. The present reference is GitHub `a9a2b689e4f3c3f62b8198eb32b123cf78e69565`, with accepted package `b5ae76e` and original R4000 authority unchanged.
- Read the original passing validation workflow; verify its saved evidence, frozen rule, amendment and runtime. Obtain M(42)=155 through that authority.
- Read the completed Aim 1 `method_records.csv`, `task_status.csv`, frozen configuration and receipts for deterministic S3/S4 reporting.
- Include completed primary/shift RNG schedules, original calibration and validation schedules, their earlier reservations, and additional applicable sources in an explicit registry inventory. Save hashes and scope. Seeds alone do not prove independent streams.
- Use a new supplementary result root. The seven default seeds are prespecified in `supplementary_config.R` and checked against all applicable reservations during genuine preparation; no formal stream has been allocated by this delivery.

The following command only inventories existing inputs; it does not prepare or submit work:

```bash
(
  set -eu
  primary=/example/rcc/tsahec_runs/aim1_n70_x42_M155_R2000_01
  validation=/example/rcc/tsahec_runs/manuscript_grid155_b5ae76e_01/validation_R4000_review.kOzeDK
  for file in "$primary/configuration.json" "$primary/preparation.json" \
              "$validation/workflow/classification.json"; do
    test -r "$file"
    printf '\n--- %s ---\n' "$file"
    cat "$file"
  done
  printf '\n--- Applicable schedule paths to review ---\n'
  find "$primary" "$validation" -type f -name rng_schedule.csv -print
)
```

## Existing functions to reuse

| Source/function | Role |
|---|---|
| `R/simulation/aim1_sensitivity.R::aim1_sensitivity_settings()` | Defines seven remaining one-factor settings and the already completed mild shift |
| `R/simulation/aim1_plan.R::prepare_aim1_plan()` | Validated sensitivity configuration, global task IDs, truth and stream schedule |
| `R/simulation/aim1_replicate.R::run_aim1_replicate(plan, setting_id, scenario_id, replicate_id)` | Existing Support simulation, paired-conduct cache and scenario-specific inference |
| `R/simulation/aim1_rcc_engine.R` | Original R4000 validation authority and accepted installed-package composition |
| `R/reporting/aim1_tables.R::summarize_aim1_tables()` | Existing sensitivity and paired lock-timing arithmetic |
| `R/reporting/aim1_tables.R::export_aim1_tables()` | Existing named outputs include sensitivity/lock_timing; dedicated S3/S4 adapters still required |

These functions must be called in the composed R4000-authorized scope. Do not bypass qualification with a supplied-debug target or a retagged result file. Keep the primary profile unchanged and pass the sensitivity key through the existing supported field.

## Implemented server files

These files are included in the supplementary deployment. Inspect the extracted copies and their hashes before the first RCC preparation.

| File | Behavior |
|---|---|
| `scripts/server_supplementary/supplementary_config.R` | Paths, seven seed assignments, expected 70/42/300/155 profile, budgets, prior schedules and manifest paths |
| `scripts/server_supplementary/run_supplementary.R` | `preview`, `prepare`, `run BATCH_ID`, `status`, `collect`; no work on source/load |
| `scripts/server_supplementary/prepare_supplementary.sbatch` | Prepare seven plans and validate all RNG reservations once on a compute node |
| `scripts/server_supplementary/run_supplementary.sbatch` | Frozen 120-slot manifest; preserve paired task ordering and resume |
| `scripts/server_supplementary/collect_supplementary.sbatch` | Verify completion and export all required supplementary results |
| `R/reporting/supplementary_tables.R` | Read-only S3/S4 aggregation from original completed results and validation records; explicit missing-data denominators |

Preparation must pass each newly reserved schedule into the collision checks for subsequent plans. All plans use global replicate IDs 1:2000; a batch must not regenerate a plan or restart numbering with a new seed. Plan-level shared-conduct caches remain accessible to both scenarios.

## Acceptance and submission checks

- Check that the seven scientific setting keys, 14 scenario cells, 120 batches and 28,000 scenario analyses match the manifests. The two kappa settings have 200 pairs/400 scenario analyses per batch; other batches have 200 analyses.
- Confirm original R4000 handoff compatibility and unchanged package/source provenance. Formal guards must remain active; test-only fixtures cannot grant formal qualification.
- Test one kappa pair: shared baseline IDs, prediction bank, allocation, checkpoint counts, locked EC IDs and recruitment must agree; outcome/bootstrap component states must differ by scenario. Each shared S5 metric contributes once.
- Verify one paired-batch and one ordinary-batch dispatch, disjoint task coverage and stable global IDs. All new component states must avoid registered history and each other, except intentional within-pair sharing represented by the plan.
- Test rho_min=.25 at both recruitment stages and final EC mixing; omission of X5 at all three Source PS fitting stages; no truncation at all three weighting stages; historical shifts only in the historical outcome logit.
- Interrupt/resume an isolated acceptance task: completed records are verified and skipped, and unfinished work uses original streams/conduct. A second active worker for the same task/pair must stop.
- Change a test configuration/source/registry: reject mixing with an existing plan. Save software-error evidence and stop; do not turn errors into statistical non-rejections.
- Check S2 requested denominators, S3 Stage 2-entry denominators, S4 separate valid counts, and S5 conduct deduplication. A missing task, duplicate row or foreign receipt must prevent a complete export.
- Keep local acceptance seeds/results separate from formal plans. This delivery uses test-only metadata, saved-result replay and a small B50/B_boot100 scientific pair regression. The local test reservations are bundled and automatically checked by formal preparation. They confer no formal qualification.

## Submission and continuation sequence

1. Verify uploaded outer/inner hashes and read back the actual RCC configuration and generated Slurm files. Inspect their paths, array bounds, resources, seeds and frozen manifest before submitting.
2. Run supplementary preview. Review seven settings, 120 slots, budgets and the 28,000-analysis total.
3. Submit one prepare job. Wait for completion and inspect its frozen plans, source/runtime hashes, registry coverage and 256,000 expected unique component states under the current scheme.
4. Submit the array only after the accepted prepare. Save Job IDs, the exact command, script/configuration copies and manifest hashes. Start with concurrency 10.
5. Submit collection with `afterok` on the array. If recovery is separately submitted, inspect and update the collection dependency rather than assuming it covers the new job.
6. Inspect durable status and Slurm timings. Resume only original failed/interrupted slots after the cause is reviewed. Keep H0/H1 pairs together and preserve shared-conduct caches.
7. Collect S2/S5 from new records, S3 fixed-input and S4 from completed primary records, and S3 validation from original validation records. Report completeness and all contributing counts.

Copy-paste commands are in the run plan and the deployed README. Read status and error snapshots before deciding whether to continue a slot. A software-error `failure.rds` blocks automatic retry. A killed process can leave an execution or shared-conduct creation lock; confirm its scheduler owner is no longer active, preserve its owner record and inspect the partial artifacts before explicit recovery. Do not clear an active or ambiguous lock, change a frozen seed, or delete a failed preparation. Returned plan schedules are saved before subsequent validation/serialization, and a failed preparation retains its current key and reservations. If interruption occurs before a planner returns, preserve the declared seeds and inspect the preparation before selecting any later namespace.
