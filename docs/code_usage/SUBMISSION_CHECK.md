# Pre-submission numerical review: what reassessment changes

**Status: selected numerical checks passed on the four original December exports.**
The additional analyses are descriptive. No production code, randomization rule, trial
record or primary result was changed. The validation of the selected rule is separate
from the original comparison between calibration candidates, which is not in these files.

## What a trial team would want to know

How many extra controls might we need, and how many assignments will still be available
when we find out? The initial plan can save enrollments relative to a fully randomized
second stage. The later check cannot reduce that initial commitment. It gives the team a
chance to recruit more concurrent controls if the first forecast was too optimistic.

These results were reconstructed independently and checked against the original
Table 6 exports. Each row concerns 2,000 simulated trials under the alternative at moderate
overlap, with 155 experimental patients and a 50% checkpoint in each arm. P uses the initial
quota and selects external controls at the end. S selects them at the checkpoint and can
increase that quota. These policies differ in both selection time and recruitment.

| Shift in X5 (SD) | Mean additional CCs, S minus P | 90th percentile of additional CCs | Trials below 155, P / S | Trials below 139.5, P / S | Trials requiring a CC majority after the checkpoint, S |
|---:|---:|---:|---:|---:|---:|
| 0 | 2.98 | 10 | 14 / 1 | 0 / 0 | 0 |
| 0.4 | 6.72 | 18 | 358 / 142 | 61 / 27 | 0 |
| 1 | 30.48 | 50 | 1,526 / 83 | 766 / 27 | 159 |
| 2 | 79.92 | 99 | 2,000 / 426 | 1,999 / 8 | 1,914 |

The benchmark is the final number of randomized concurrent controls plus the effective
sample size of the locked external controls **after the final weight refit**. The cutoffs
are strict: below 155 and below 90% of 155. They do not define test failure or guarantee
precision or power. The post-checkpoint majority compares *remaining assignments*, not
the total sample, time to completion or a realized delay. The 90th percentile is the
observation at ordered position 1,800 of 2,000. It is not a recommended cap.

| Shift (SD) | Only P below 155 | Only S below 155 | S minus P, percentage points (paired MCSE) | Mean gap in all trials, P / S |
|---:|---:|---:|---:|---:|
| 0 | 13 | 0 | -0.65 (0.18) | 0.024 / 0.003 |
| 0.4 | 266 | 50 | -10.80 (0.86) | 1.533 / 0.604 |
| 1 | 1,460 | 17 | -72.15 (1.04) | 13.551 / 0.648 |
| 2 | 1,574 | 0 | -78.70 (0.92) | 74.789 / 0.984 |

The gap is the positive part of 155 minus the final proxy, zero when the target is reached.
For each matched pair, subtract the P shortfall indicator from the S indicator. The Monte
Carlo standard error is the sample SD of these differences divided by the square root of
2,000, scaled to percentage points. Pair within a shift only. Different shifts use different
streams. Shortfall frequency need not increase monotonically: both the size of the increase
and the weights fitted at the end change with the patient mix.

### What the checkpoint and the recruitment budget mean

In the prespecified 0.4 SD setting, the following post hoc results use the original
2,000 pairs under H1. Both arms were exactly at their thresholds in 345 trials.
The experimental arm was above its threshold in 877; control was above it in 778.
These are mutually exclusive under the first joint crossing rule. The excess accrual
in one arm **before** reassessment is distinct from a change in the total control quota.

For example, in replicate 470 the forecast ESS was 118.57. The initial targets were
155 and 37. The thresholds were 78 and 19 but the counts at reassessment were 88
and 19. The 168 selected historical patients had an ESS of 107.79. The revised CC
target was 48: 11 extra, but 29 still to enroll, alongside 67 experimental patients.
The final refit on the same EC set gave ESS 139.14. No second adjustment was made.
This is an illustration, not an estimate of a typical trial.

The mean increase was 6.718 over all trials and 10.915 among the 1,231 requiring
an increase. With no additional budget constraint, increases strictly exceeded 7,
10, 15 or 18 in 758, 558, 304 or 182 trials, respectively. These are counts above a
reserve **relative to each trial's initial quota**, not a fixed total enrollment
limit or the results of rerunning with a cap. The cap experiment (4,000 paths) is
separate. The 0.4 SD results do not imply that 18 is a general recommendation.

### Interpretation of the exploratory 2 SD setting

> An average above 155 did not mean that every trial reached the planning target. With a
> two-standard-deviation shift, the final number of concurrent controls plus the effective
> sample size of the external controls averaged 161.9 after reassessment. The sum fell
> below 155 in 426 of 2,000 trials (21.3%), but fell below 90% of that target in only
> 8 (0.4%). The additional recruitment was substantial. In 1,914 trials (95.7%),
> more than half of the assignments remaining at the checkpoint had to go to the
> concurrent control arm.

This paragraph belongs with Table 6, **not** the separate 1,200-replicate timing comparison.
In that experiment the corresponding count below 155 is 253/1,200 (21.08%). Its trials
share baselines across all shifts and times. The difference in denominators is intentional.
Do not pool these experiments or treat a higher allocation fraction as a measured delay.

### Suggested Discussion text

> Even if a trial team can recruit 70 concurrent controls in total, it may be difficult
> to assign more than half of the patients still to be enrolled to the control arm.
> Before choosing a checkpoint, investigators
> should specify which changes in the mix of patients are plausible and how many of the
> remaining assignments can reasonably go to the control arm. They can then compare
> candidate times using the same historical database. If none leaves enough room to
> correct an optimistic forecast, the initial control target or the proposed use of
> external controls needs to be reconsidered.

This is planning advice, not a rule that changes the design during a trial. No optimal
checkpoint was estimated. A binding cap on the remaining allocation would be a different
design and would require its own evaluation.

## What was independently checked

A separate Python/C++ implementation used the registered seeds, baseline distributions,
randomization lists and analysis definitions in the study code. It generated new synthetic
records from the specified streams rather than reading the RCC output. It used a separate
logistic fit and random variate implementation. It is not the original R environment, an
exact record-by-record comparison, or a certification of package-specific numerical recovery.
The simulation check is distinct from the small CSV readers provided here. The authors'
versioned R implementation remains the source for the manuscript.

* Fixed input: 48,000 primary method analyses, 24,000 shift analyses and 28,000 sensitivity
  analyses. Each used 1,000 bootstrap samples within the final groups, refitting the
  external weights where applicable. The comparison included the six randomization-only
  cells; Table 5 displays only the two at moderate overlap. The 20 displayed rows agreed
  for rejection, coverage, bias and RMSE at the reported precision. Under the alternative,
  support-screening top-up rates were 0%, 43.40% and 51.55% at high, moderate and low
  overlap. The corresponding mean final CC counts were 16.0, 40.9 and 117.4.
* Table 6: the S minus P rejection differences under the alternative were -0.30, 1.30,
  3.25 and 14.60 percentage points. At a one-SD shift, 149 pairs rejected only with S
  and 84 only with P. At two SDs the counts were 373 and 81. The shifts change the
  marginal risk difference; use the shift-specific truth, not 0.15 throughout.
* Table S2: the seven one-factor settings reproduced the displayed rejection and coverage
  rates and the rounded bias and RMSE. Changing the historical log odds by -0.20 raised
  the fixed-input null rejection rate from 5.80% to 16.60%; changing it by +0.20 lowered
  it to 1.05%. A baseline reassessment cannot establish that control outcomes are
  comparable. These are stress tests, not evidence of error control under outcome drift.
* Table 7: the frozen rule opened Stage 2 at 36 responses (162 experimental patients)
  or 37-49 responses (155 experimental patients). Of 4,000 trials per scenario,
  714 opened Stage 2 under the null and 3,641 under the alternative.
  The comparative test was positive in 29 and 3,169; early positive
  decisions numbered 0 and 133. Mean new enrollments were 105.51425 and 248.12175
  versus 126.0700 and 352.6325 under the same Stage 1 paths with equal randomized
  groups. The initial calibration search was **not** re-executed.
* The separate timing pilot reproduced the event counts in the 12 timing cells. At one SD
  the 30%, 50% and 70% thresholds gave 106, 55 and 24 shortfalls versus 9, 102 and 572
  CC majorities out of 1,200. The three fixed-database examples reproduced planned and
  final CC counts, numbers below target and allocation-limit exceedances across the 36
  post-Stage 1 cells. An independent rerun of the 4,000-pair [policy comparison](POLICY_DECOMPOSITION.md)
  reproduced the shortfall and RMSE contrasts. At one SD and 50%, adaptive increases
  avoided 293 shortfalls seen with a fixed increase of 32 but introduced 69 in the other
  direction. Both policies missed in 92 trials. The nearly equal RMSEs do not establish
  equivalence. The fixed increment was a retrospective benchmark.

### Keep the denominator in the sentence

Under the alternative, 3,302/4,000 (82.55%) reached a positive development decision.
Of all trials started, 3,169/4,000 (79.225%) had a positive randomized comparison;
among trials that opened Stage 2 the same 3,169 represent 87.04% of 3,641. A Stage 1
signal is not a comparative efficacy claim. The 80% criterion concerns the first
quantity, not either of the other two. If the clinical objective is an 80% chance of
a positive randomized comparison among all trials started, the current evaluation
does not establish it. Changing that objective would require a new design assessment.

## Final check on the original records

Keep the files outside the checkout. Use the unmodified CSVs in the four private
directories named in the [December mapping](https://github.com/Kathryn20/TSAH-EC-code/blob/12fea95e8053d01ee76401513bb4c365222e866a/README.md).
No patient-level files, job submissions, R installation or new simulations are needed
for the following check. Run from the root of the review branch with Python 3.10+:

    python3 tests/test_control_shortfalls.py
    python3 development/pilots/check_reported_tables.py F01 F02 F03 F04

Replace F01, F02 and F03 with the three directories containing method_records.csv.
F04 is the validation review directory containing workflow/trial_records.csv.
The program rejects a different SHA-256 for any of the four files. It checks the
fixed design, rosters, one-sided decisions, two-sided Wald intervals, selected
rejection and coverage counts, paired comparisons, validation paths and enrollment
totals. It prints bias and RMSE for comparison. To inspect only the new diagnostic:

    python3 development/pilots/check_control_shortfalls.py F01 F02

For the numerical summaries that support the case-mix comparison, run:

    python3 tests/test_table6_precision.py
    python3 development/pilots/table6_recruitment.py F01 F02
    python3 development/pilots/check_table6_precision.py F01 F02

The last two commands emit the [recruitment](diagnostics/table6_recruitment.csv)
and [precision](diagnostics/table6_precision.csv) CSVs to stdout. The first checks the
worked example and summarizes uncapped demand, overshoot and shortfall counts under H1.
The second covers both hypotheses. Each row uses the scenario-specific true marginal
risk difference on the probability scale; bias, SD, RMSE and SE are in percentage
points. Coverage is for two-sided 95% Wald intervals. Monte Carlo errors describe
simulation uncertainty. No confidential exports are needed to read the summaries.

The CSV readers were tested on the original exports. A mismatch should be investigated
before publication; retain the file hashes and report the first discrepancy rather
than modifying the input files. These checks complement, not replace, the authors'
[Table 6](https://github.com/Kathryn20/TSAH-EC-code/tree/12fea95e8053d01ee76401513bb4c365222e866a/docs/table6),
[supplement](https://github.com/Kathryn20/TSAH-EC-code/tree/12fea95e8053d01ee76401513bb4c365222e866a/docs/supplementary)
and [validation](https://github.com/Kathryn20/TSAH-EC-code/tree/12fea95e8053d01ee76401513bb4c365222e866a/exports/TSAH-EC-RCC-b5ae76e/aim2_validation_R4000)
archive checks. They do not validate the original calibration, compare every saved
replicate with the independent run, or establish clinical transportability.
