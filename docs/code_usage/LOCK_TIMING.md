# Lock timing in TSAH-EC: exploratory operational pilot

**Question.** What does a second, outcome-blind recruitment decision change, and how much room is left to implement that decision? This is a separate baseline-only experiment. It does not replace Aim 1, validate Aim 2 or change any frozen source, production target, analysis rule or randomization probabilities in an ongoing trial.

## Follow one simulated trial from the forecast to the remaining assignments

This is replicate 1 from the R timing experiment, not a patient dataset, a typical trial, or a proposed default. The response count 42 out of 70 is an **input** that sets the experimental target at 155. The 70 baseline records were not selected for having 42 responses. None of these 70 patients is included in the randomized comparison.

There are 300 candidate historical records. The median forecast of the effective sample size (ESS) is 118.139. The initial number of concurrent controls (CCs) is max(16, ceiling(155 − 118.139)) = 37. No historical patients are selected for the final analysis at this point. Compare three ways of running the trial with the same initial allocation list. The shifted rows use the same one-SD change in X5 throughout Stage 2.

| Stage 2 case mix | Check after each arm reaches | Minimum E / CC | Actual E / CC | Historical IDs selected | ESS at check | Final CC target | E / CC still needed | Final ESS |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Unchanged | 50% | 78 / 19 | 78 / 20 | 152 | 125.05 | 37 | 77 / 17 | 145.71 |
| Shifted | 50% | 78 / 19 | 78 / 20 | 164 | 60.76 | 95 | 77 / 75 | 77.69 |
| Shifted | 70% | 109 / 26 | 109 / 28 | 164 | 60.80 | 95 | 46 / 67 | 77.16 |

E denotes experimental treatment. In the shifted 50% row, 164 records pass screening but their weights are unequal. The resulting ESS is only 60.76. The team raises the total CC target from 37 to ceiling(155 − 60.76) = 95. **58 is the increase in the target, not the number of CCs still to recruit.** With 20 already enrolled, 75 more are needed: 17 from the original plan and 58 added at reassessment.

Delaying the check to 70% leaves 67 CCs and 46 experimental patients to enroll. The final targets are unchanged, but controls now account for 59.3% of remaining assignments instead of 49.3%. These are alternative trial designs, not two opportunities to change the same trial. Equal counts of selected records need not mean identical IDs. Each design fixes its selected IDs at its own checkpoint and re-estimates weights only at completion.

This particular increase was large: at the one-SD shift and 50% check, 60 of 1,200 replicates required at least 58 extra CCs. Across all 1,200 paths with that shift, 106, 55 and 24 fell below the final ESS benchmark at 30%, 50% and 70%, respectively. In contrast, 9, 102 and 572 needed more CC than experimental assignments after the pause. These counts concern a planning benchmark and remaining assignments, not statistical power or actual accrual failures.

After the full R run below, reproduce these rows and counts from the repository root:

```r
z <- read.csv("../lt-run/replicates.csv")
x <- subset(z, replicate_id == 1 &
            ((shift_SD == 0 & kappa == .5) | (shift_SD == 1 & kappa %in% c(.5,.7))))
cols <- c("shift_SD", "kappa", "forecast_ESS", "planned_CC", "threshold_E",
          "threshold_CC", "E_at_lock", "CC_at_lock", "n_locked", "operational_ESS",
          "final_CC", "topup_size", "remaining_E", "remaining_CC", "final_ESS")
print(round(x[cols], 3), row.names = FALSE)
u <- subset(z, shift_SD == 1)
stopifnot(nrow(u) == 3600, all(table(u$kappa) == 1200),
          all(u$remaining_CC == u$final_CC - u$CC_at_lock),
          all(u$topup_size == u$final_CC - u$planned_CC),
          sum(u$kappa == .5 & u$topup_size >= 58) == 60)
print(aggregate(cbind(P_I_below_M, P_CC_gt_E) ~ kappa, u, sum))
```

See [the separate paired analysis](POLICY_DECOMPOSITION.md) for comparisons holding the timing and selected ECs fixed.

## Reproduce from the repository root

Base tested: a9a2b689e4f3c3f62b8198eb32b123cf78e69565. Use a full checkout and the project's prototype dependencies. Reference environment: R 4.5.0, brglm2 0.9.2, detectseparation 0.4.0, jsonlite 1.9.1. No additional R packages required. Use fresh output directories outside the repository.

    Rscript --vanilla tests/test_lock_timing.R
    Rscript --vanilla development/pilots/run_lock_timing.R ../lt-smoke 3 1 1000 reference
    Rscript --vanilla development/pilots/report_lock_timing.R ../lt-smoke ../lt-smoke-report
    Rscript --vanilla development/pilots/run_lock_timing.R ../lt-run 1200 8 1000 cached 746128903
    Rscript --vanilla development/pilots/report_lock_timing.R ../lt-run ../lt-report

Arguments: new output folder, independent replicates, cores (1 on Windows), prediction count, engine and optional seed. The smoke run is a software check, **not additional evidence**. It deliberately uses the first three streams of the pilot. Do not append it. Before running a new experiment, select a new seed, check any other reserved trial streams and record the design. The fixed worked example checks the seven-integer states against the five registry files under:

- exports/TSAH-EC-aim1-launch/TSAH-EC-aim1-launch/prior_rng
- results/aim1_current_debug/20261118_pair02/known_RCC_reservations

These checks detect duplicate **starting states** only, not every possible substream overlap or any private registry. Replicate streams do not depend on worker scheduling. The six conduct components advance by one L'Ecuyer-CMRG stream each. There are no outcome or bootstrap draws. Block RDS files are provisional; only a completed replicates.csv with the requested balanced grid should enter reporting. Verify the source_md5.csv snapshot, run.json, registries.csv and R session information.

## Implementation

- Conditional on a fixed **design input**, not a realization conditional on Stage 1 outcomes: n_S=70, x=42 supplied separately, M=155, n_H=300, lambda=0.50, minimum CC fraction=0.10, planning quantile=0.50. Stage 1 baselines are drawn unconditionally. The synthetic two-component historical cohort is redrawn between replicates but fixed across all 12 policies within each replicate. A fixed historical source across all hypothetical trials is a different question.
- Each replicate uses one forecast, initial assignment list, history and sequence of trial baselines. The only shift adds 0, 0.10, 0.25 or 0.50 to Stage 2 X5 throughout enrollment (0, 0.4, 1 or 2 trial SDs). Kappa = 0.30, 0.50, 0.70 is a fraction of **both initial arm quotas**, not a fraction of calendar time. Fit, screen, review, lock and top up via implement_stage2. Operational review assumes the synthetic sources are harmonized. The initial CC commitment can increase but never decrease. No assignment cap is imposed beyond the fixed design quotas.
- The reference engine calls plan_ec_information directly. The optional cached engine uses the same source fit, predictive RNG order, sample variance, endpoint range, local radius, type-7 1%/99% winsorization, Kish ESS and planning quantile. It orders the historical logits once and checks both neighbours in each sorted predictive sample, including gaps. It avoids rebuilding complete patient frames and per-draw ID logs. It is for this pilot only. Tests compare forecast draws and full trajectories against the native functions; the checks do not prove equivalence for every dataset.
- Planning-only uses aim1_implement_planning_only with the unchanged initial quotas. It screens ECs at **completion**, not at an earlier landmark. Its result is repeated across kappa, not three independent controls. Thus a comparison to reassessment changes both screening time and the ability to top up. It is a policy comparison, not an isolated causal effect of increasing the CC quota.

## Endpoints and safeguards

- rE=M-E_at_lock and rC=final_CC-CC_at_lock subtract observed counts (including overshoot). The trial-specific fraction is rC/(rE+rC). Strict events use rC>rE and rC>2*rE, so ties are excluded. If both remaining quotas are zero, the fraction and its two events are NA; n_with_remaining reports the denominator. All trials still inform proxy outcomes. This is a requirement for remaining assignments, **not** a patient-level randomization probability, duration, refusal rate or operational failure probability.
- I_X = final_CC + final_ESS. For the latter refit source weights on the completed trial versus the **locked** ECs, without rescreening or observing outcomes. Forecast and operational ESS fields report recruitment credits. Ineligible or failed fits get zero credit plus status flags; other errors halt the run. No patient outcomes, bootstrap fallback, outcome drift test or analysis-stage mixing-weight cap enter I_X. It is not Fisher information or a power guarantee. Gap = max(M - I_X, 0) averaged over **all** trials. P_I_below_90pct_M captures larger gaps.
- shortfall_avoided and shortfall_introduced are unconditional joint frequencies (only planning alone fell short; only reassessment fell short). Their difference, introduced minus avoided, equals change_in_shortfall_risk. A more favorable average does not imply protection in every trial.
- landmarks.csv reports cell means and MCSEs. Rates are fractions. paired_contrasts.csv reports **later minus earlier** within replicate. MCSE uses the sample SD of paired differences divided by the square root of the number of contributing pairs. Zero events imply no observed events, not a true risk of zero. Do not pool the 12 cells as independent trials.
- The report writes a two-panel PDF and a LaTeX table (requires booktabs) under timing/. In the table, the mean post-lock CC fraction and the two strict allocation events use trials with positions remaining; proxy shortfall and mean gap use all trials. The table reports percentages, unlike the CSV summaries. When a third argument is passed to the report script (directory with independent Python landmarks.csv and paired_contrasts.csv), compare_*.csv files use R minus Python and sqrt(SE_R^2 + SE_Python^2) for independent runs. Undefined standardized differences are NA. Descriptive only: the metrics are dependent, with many rare counts, and the two runs differ in numerical handling of difficult logistic fits.

## Optional check of pre-existing production records

Use only one saved setting per directory, from the parent project. This does not infer missing cells or link different independent plans by integer ID.

    source("R/load_aim1.R")
    source("development/pilots/lock_timing.R")
    source("development/pilots/lock_timing_summary.R")
    lt_saved("path/to/one/run", "primary")

Allowed single settings are primary, mild_baseline_shift, kappa_030 and kappa_070. Both method_records.csv and task_status.csv with the full requested roster are needed. The diagnostic requires one complete moderate-overlap H1 support roster (2,000 tasks, M=155), with the original table reader's qualification checks. It rejects test-only data by default, mixed settings and incomplete or unresolved target records. H0 and H1 may reuse recruitment: take H1 once only. No linkage across separate runs is implied. A CC-only fallback contributes zero EC credit to the **recorded final branch** proxy. That proxy can differ from the pilot's pre-outcome proxy. Do not pool the two.

The allow_fixture switch is for local testing only. The base repository debug pair is a fixture, not a formal result. The reader has not been certified on private production exports. If the required schema differs, inspect the version and provenance rather than bypassing checks.
