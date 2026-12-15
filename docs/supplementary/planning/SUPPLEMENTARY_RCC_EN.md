# Supplementary simulations on FSU RCC

**Status: executable supplementary controller implemented and locally tested; no RCC preparation or jobs have been run. The two local scientific test packets and one same-stream reference analysis are test-only and outside the formal 28,000-analysis budget.**

This document covers Tables S1–S5 in manuscript commit `694d696a462ed4579394ac8a582de58c10506556`. The reviewed base GitHub revision is `a9a2b689e4f3c3f62b8198eb32b123cf78e69565`; its relevant Aim 1 files match the sealed `fd5d1c6` deployment. New supplementary controller/reporting files are identified by the deployment SHA256 manifest. The accepted installed statistical package remains `b5ae76e`.

The supplementary entry reuses the existing sensitivity methods and R4000 authority bridge, with a new 120-slot dispatcher and deterministic S3/S4 reporting adapters. Use `scripts/server_supplementary/run_supplementary.R`. The completed primary/Table 7 80-slot launcher remains unchanged.

## 1. What needs to run

| Table | Content | Work required |
|---|---|---|
| S1 | Prespecified sensitivity settings | Export/check settings; no new trials |
| S2 | Seven Support sensitivities, reported separately under H0/H1 | New fixed-input Stage 2 runs |
| S3 | EC CC-only use and CC recruitment cap | Summarize existing Aim 1 and independent-validation records |
| S4 | Empirical ATE SD and mean bootstrap SE | Summarize existing stable-baseline Aim 1 records |
| S5 | Lock timing at kappa .30/.70 | Reuse the same two kappa experiments included in S2 |

The completed mild Stage 2 baseline-shift experiment belongs to Table 7 and is not repeated. Commented-out manuscript table shells do not add tasks to this plan.

## 2. Inputs

| Input | Value or source |
|---|---|
| Stage 1 baseline sample and supplied response count | `n_S=70`, `x=42` |
| Experimental-arm and control-information target | Read `M(42)=155` from the original passing Aim 2 handoff; stop if the expected value differs |
| Historical pool and overlap | `n_H=300`, `lambda=.50` |
| Scenarios | H0: trial pE=pC=.45; H1: trial pE=.60, pC=.45 |
| Planning priors | Experimental Beta(1,1); control Beta(4.5,5.5) |
| Primary rules | Working Source PS + Normal prediction; Support screening; kappa=.50; rho_min=.10; xi=.50; CC cap=M |
| Analysis | One-sided alpha_star=.05; two-sided 95% Wald coverage |
| Budget | R=2000 per sensitivity/scenario; B=B_boot=1000 |
| Seeds | Prespecified `2026112491:2026112497`, in the setting order below; not reserved until genuine preparation. Preparation checks all registered states and rejects reuse |
| Prior RNG inputs | Original calibration/validation and failed-prepare reservations, completed Aim 1 schedules and their inherited extra reservations, bundled local-test reservations, and additional applicable schedules |

Fixed-input Aim 1 generates Stage 1 baselines and supplies x separately. It does not generate Stage 1 outcomes, run a Stage 1 gate, search PreP, or recalibrate the selected rule. The original complete-design validation remains an immutable qualification input.

Use these existing RCC inputs:

```text
Validated rule and original R4000 authority:
/example/rcc/tsahec_runs/manuscript_grid155_b5ae76e_01/validation_R4000_review.kOzeDK

Completed primary Aim 1 results:
/example/rcc/tsahec_runs/aim1_n70_x42_M155_R2000_01

Reviewed Aim 1 source deployment:
/example/rcc/TSAH-EC-aim1-fd5d1c6
```

Reuse the original validation R runtime, R library and unchanged budget amendment. A package version string alone does not identify the accepted build. The R4000 authority bridge in `R/simulation/aim1_rcc_engine.R` must remain in the supplementary workflow; a bare installed-package handoff is not a verified substitute.

## 3. Seven one-factor settings

All rows use Support, moderate overlap and stable trial baselines. Only the listed factor changes.

| Code key | Change | Application |
|---|---|---|
| `kappa_030` | kappa=.30 | Earlier operational reassessment/lock |
| `kappa_070` | kappa=.70 | Later operational reassessment/lock |
| `rho_min_025` | rho_min=.25 | Minimum CC at planning/reassessment; final EC mixing cap becomes .75 |
| `no_truncation` | No weight truncation | Planning, operational reassessment and final analysis, including bootstrap refits |
| `omit_x5` | Omit X5 from Source PS | All three fitting stages; retain X5 in data generation and the outcome model |
| `historical_minus_020` | beta_H=-.20 | Add -.20 to the historical control-outcome logit; trial risks unchanged |
| `historical_plus_020` | beta_H=+.20 | Add +.20 to the historical control-outcome logit; trial risks unchanged |

Historical beta_H is a log-odds shift, not a percentage-point shift. All seven settings retain trial true ATE 0 under H0 and .15 under H1. Supply the sensitivity code key through the validated planning interface; manually changing the primary top-level kappa/rho fields will fail its primary-profile checks.

## 4. Batch layout and pairing

The fixed budget is **28,000 Support scenario analyses in 120 array slots**. See [the setting manifest](SUPPLEMENTARY_RCC_TASKS.csv) and [the complete batch manifest](SUPPLEMENTARY_RCC_BATCHES.csv).

| Array slots | Setting | Contents of each slot |
|---|---|---|
| 1–10 | kappa_030 | 200 replicate pairs; H0 then H1 within each pair; 400 scenario analyses |
| 11–20 | kappa_070 | 200 replicate pairs; H0 then H1 within each pair; 400 scenario analyses |
| 21–40 | rho_min_025 | 10 H0 slots followed by 10 H1 slots; 200 analyses per slot |
| 41–60 | no_truncation | Same H0/H1 split |
| 61–80 | omit_x5 | Same H0/H1 split |
| 81–100 | historical_minus_020 | Same H0/H1 split |
| 101–120 | historical_plus_020 | Same H0/H1 split |

For each kappa/replicate pair, H0/H1 share Stage 1 and historical/trial baselines, predictive draws, allocation, recruitment and the EC lock. Outcomes and bootstrap streams are scenario-specific. Keep the pair in one batch and execute the two scenarios sequentially, using the same plan-level shared-conduct cache. Splitting the two scenarios into independent concurrent workers would conflict with the existing conduct-creation lock.

For S5, operational ESS, forecast discrepancies, recruitment and lock metrics contribute once per shared conduct, for each available measure. Final ESS remains scenario-specific with its evaluable count. S2 reports inference and final CC by scenario. These same runs generate both tables.

The other five settings retain separate H0/H1 packets. This plan does not claim pairing across different sensitivity settings. The component scheme implies 28,000 registered states per kappa plan and 40,000 per other plan, or 256,000 in total. Preparation derives and verifies the actual schedule once. The original primary plan’s additional prior schedules are inherited automatically, including its two debug/contract reservation files. The bundle also retains local debug-test reservations in `provenance/local_test_rng_schedule.csv`; these are automatically added to the prior-state checks.

## 5. Server workflow

Use a separate deployment `/example/rcc/TSAH-EC-supplementary/` and result root `/example/rcc/tsahec_runs/supplementary_run01/`. All commands below are explicit operator steps; this delivery has executed none on RCC.

After uploading the archive and sidecar to `/example/rcc`, verify and inspect the entry without preparing or submitting:

```bash
(
  set -euo pipefail
  cd /example/rcc
  sha256sum -c TSAH-EC-supplementary-20261124.tar.gz.sha256
  test ! -e TSAH-EC-supplementary
  tar -xzf TSAH-EC-supplementary-20261124.tar.gz
  export TSAHEC_SUPPLEMENTARY_PROJECT=/example/rcc/TSAH-EC-supplementary
  bash "$TSAHEC_SUPPLEMENTARY_PROJECT/scripts/server_supplementary/submit_supplementary.sh" check
)
```

If the deployment was already extracted, preserve it, run its inner `sha256sum -c SHA256SUMS`, then run `check`; do not overwrite it. The check reads the original validation runtime metadata, verifies the accepted package and displays the 120 slots. It creates no result directory or random streams.

Review `scripts/server_supplementary/supplementary_config.R`. Optional environment overrides are `TSAHEC_SUPPLEMENTARY_OUTPUT`, `TSAHEC_SUPPLEMENTARY_VALIDATION_REVIEW`, `TSAHEC_SUPPLEMENTARY_PRIMARY_RESULTS`, `TSAHEC_SUPPLEMENTARY_PRIOR_LIST` (one additional CSV path per line), and `TSAHEC_SUPPLEMENTARY_SEEDS` (seven comma-separated integers in the documented setting order). Set any overrides before preparation and preserve them with the run. The original runtime helper supplies the exact saved `R_LIBS_USER` and canonical Rscript; no package reinstallation is performed.

After reviewing the deployment, the later execution sequence is:

```bash
export TSAHEC_SUPPLEMENTARY_PROJECT=/example/rcc/TSAH-EC-supplementary
entry="$TSAHEC_SUPPLEMENTARY_PROJECT/scripts/server_supplementary/submit_supplementary.sh"

# Step 1: submit one preparation job; do not run the next step yet.
bash "$entry" prepare

# Step 2: after the preparation job completes with 0:0, inspect frozen status.
bash "$entry" status

# Step 3: after reviewing 120 not-started batches, submit array + afterok collector.
bash "$entry" submit

# Step 4: read durable progress and scheduler accounting.
bash "$entry" status
```

Execute these steps separately. Prepare freezes seven plans and all tasks/streams once, with zero patient or bootstrap generation. Array submission refuses duplicate full-array submission and saves exact commands, environment, script copies and Job IDs. Collection waits for successful completion of the array and independently verifies the saved results.

| Stage | File | Output |
|---|---|---|
| User entry | `user/supplementary_rcc.R` | Loads interfaces only |
| Prepare | `prepare_supplementary.sbatch` | Seven plans, 28,000 tasks, 256,000 states, hashes and preparation receipt |
| Array | `run_supplementary.sbatch` | Verified lightweight completions, shared conduct, status, timings and failure context |
| Collect | `collect_supplementary.sbatch` | S1–S5 CSVs and collection receipt |

The full checklist, including recovery, is in [the execution checklist](SUPPLEMENTARY_RCC_CHECKLIST_EN.md).

Proposed resource requests follow the successful primary run: prepare 1 CPU/32 GiB/2 hours; each array slot 1 CPU/16 GiB/24 hours; collection 1 CPU/16 GiB/12 hours; account/partition `genacc_q`; initial concurrency `1-120%10`. Set OMP, OpenBLAS and MKL threads to 1. These are engineering requests for review, not measured supplementary requirements.

Completed Support method components averaged 43.5855 seconds across the primary study. Their timer excludes the shared baseline generation and EC-planning work. Scaling 28,000 analyses gives about **339 core-hours for method components**, with baseline/forecast work, authority verification, receipts/checkpoints, preparation, I/O and queueing still to add. Ten continuously occupied cores correspond to about 34 hours for those components, not an end-to-end forecast. New settings can change the rate. A paired kappa slot has twice as many scenario analyses as an ordinary slot and must be timed accordingly.

## 6. Outputs and reporting rules

| Output | Content and denominator |
|---|---|
| `tableS1_settings.csv` | Prespecified settings and fixed inputs |
| `tableS2_sensitivity.csv` | 14 setting/scenario cells: rejection and MCSE, bias/RMSE in pp, 95% coverage, CI availability, mean final CC; retain all requested R for rejection |
| `tableS3_fallback_limits.csv` | 9 fixed-input overlap/method groups plus 1 complete-design validation group, each with H0/H1 values |
| `tableS4_bootstrap_se.csv` | 10 display groups by H0/H1: empirical ATE SD and mean stored bootstrap SE in pp, each with its contributing n |
| `tableS5_lock_timing.csv` | 2 kappa rows: shared operational/forecast/recruitment/lock summaries once per conduct; final ESS separately by scenario |
| Audit/status files | Configuration, seven plans, requested tasks, batch/RNG schedules and coverage, source/input hashes, scalar method records, task status, timing, receipts and errors |

S2 estimation and recruitment use evaluable records, with counts. Coverage uses valid 95% intervals; availability is R_CI/R. When all decisions are known, rejection MCSE is `100*sqrt(p*(1-p)/R)` in percentage points. Otherwise report unresolved counts and rejection bounds; do not recode unresolved decisions as negative.

S3 fixed-input denominators are all requested replicates. The validation denominator is all original complete-design paths entering Stage 2 with M>0, including later failures; it is not 4000 automatically. EC CC-only use includes empty/unusable pools and numerical fallback. RCT CC-only by design is excluded. Count final CC cap attainment using actual final CC=M and disclose missing enrollment; an enrollment above M is a consistency error.

S4 uses existing estimates and SEs: sample SD of evaluable ATE estimates, and mean SE among valid-CI records with finite SE. Multiply by 100 for pp and retain separate counts. Display the moderate-overlap RCT once per scenario, following the main table; do not pool the three independent RCT groups. No new bootstrap is needed.

The collector reuses `summarize_aim1_tables()` for S2/S5 and calls the new `summarize_supplementary_diagnostics()` for S3/S4. All final tableS-prefixed files are exported together. S3/S4 can also be exported separately with `export_supplementary_diagnostics(primary_records, primary_tasks, validation_records, output_dir)` to a new diagnostics-only directory; keep it outside the future fresh supplementary result root. These reporting calls allocate no streams and run no trial/bootstrap.

## 7. Completion criteria

The final supplementary export requires all 28,000 requested scenario records, unique task/method identities, no unaccounted execution errors, verified pairing, source/runtime consistency, and declared evaluable counts. Partial diagnostic summaries remain labelled incomplete. Retain completed results on resume and preserve error snapshots; do not replace failed tasks with new seeds.

Successful new runs should keep sufficient scalar fields, RNG/identity evidence, status and per-batch timings to reproduce S2–S5. Failure diagnostics are retained. Full successful predictive banks and bootstrap indices are not required by these table definitions. The shared-conduct cache must remain available for pairing and resume.

These are fixed-input sensitivity analyses of the validated primary target. They do not recalibrate a sensitivity-specific design or establish new complete-design validation criteria.
