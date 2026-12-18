# Timing, balance and prognostic sensitivity

These post hoc diagnostics use the [paired synthetic experiment](../POLICY_DECOMPOSITION.md) at the fixed design input x = 42, M = 155. Each of 4,000 independent replicate IDs shares the Stage 1 sample, history, forecast and recruitment stream across settings. They are not the R timing pilot, Table 6 or the complete-design validation. No archived participant-level files are included.

## Reproduce

Run from the repository root with assertions enabled, using new output directories. Tested with Python 3.12.16, NumPy 2.3.5 and SciPy 1.17.0.

    python3 tests/test_checkpoint_diagnostics.py
    python3 tests/test_revision_tables.py
    python3 tests/test_table6_precision.py
    python3 development/pilots/policy_decomposition.py ../paired-new --replicates 4000 --jobs 5
    python3 development/pilots/check_policy_pairs.py ../paired-new
    python3 development/pilots/checkpoint_diagnostics.py ../paired-new ../diagnostics-new --jobs 6

The diagnostic replay checks all seven original measures exactly before writing any summaries. In the reference run the records.npy SHA-256 was 4e5334b2a8c6b3d42f8a69ce2a4b8c7b61316443ddc81e56ac2792270c13f3d2, with no adjusted fit retries. Seed: 93126741. Floating-point libraries can differ. Compare the three new CSV files against those here. The numeric regression fixture table_rows.tex contains the four table bodies only, not the manuscript. Its labels, row order, counts and rounding are used by the table tests. The fixed-database table uses the post-Stage 1 panel of development/planner/example.csv; see development/pilots/check_manuscript.py for the 24-bound adjustment within each pool.

## Reading the CSV files

- [timing.csv](timing.csv): four shifts, policy T under the original alternative. Contrasts use 70% minus 30% and paired Monte Carlo standard errors. RMSE is the square root of mean conditional squared-error risk.
- [balance.csv](balance.csv): 12 cells, T. The target is met if final CC count plus the final refitted EC effective sample size is at least 155. met_d_gt10 counts trials meeting the target with maximum absolute standardized mean difference above 0.10. The standardizer uses the two unweighted population variances. The cutoff is descriptive, not a borrowing criterion.
- [prognosis.csv](prognosis.csv): 192 cells (4 shifts, 3 times, 4 policies, 2 slopes, null and alternative). P screens at the end; L locks at reassessment without changing quotas; T permits adaptive increases; A adds 32 subject to the cap. P repeats across times by construction. The within-path CC-only estimator uses the very same randomized patients, not a fresh equal-allocation trial. Differences subtract the CC-only estimator's performance from the hybrid estimator's performance. Suffixes _pp and _pct denote percentage points and percent.

The baseline SD of X5 is 0.25. Its log odds coefficient per SD changes from 0.07 to 0.50; we recalibrate to marginal control and experimental response probabilities of 0.45 and 0.60 at zero shift under the alternative. Truth is integrated separately for each shift. The two sources share the conditional control response model. No change in the enrollment rule, no bootstrap, no rejection rate or coverage inference.

At a 1 SD shift and the 50% checkpoint, 2,150 of 3,839 T paths reaching the target had a maximum absolute standardized difference above 0.10. With the stronger prognostic effect and no treatment effect, mean hybrid bias was 1.733 vs 0.066 points using randomized patients alone, but RMSE was 5.731 vs 7.310 points. Meeting the planning target does not guarantee balance or unbiased estimation.

## Separate check of the R exports

See [archive instructions](../SUBMISSION_CHECK.md). Run only on unmodified files kept outside the checkout.

    python3 development/pilots/check_table6_precision.py F01 F02

This additional read-only check requires the two frozen Table 6 exports. It reports bias, empirical SD, mean and RMS bootstrap SE, RMSE, coverage among available intervals, missing intervals, fallback and rejection counts. We tested the reader with synthetic fixtures and ran it on the original exports after verifying their SHA-256 digests. The [precision summary](table6_precision.csv) has 16 rows: two strategies, two hypotheses and four shifts. The [recruitment summary](table6_recruitment.csv) reports the post hoc paired comparisons under the alternative, including the number of trials in which the uncapped increase exceeded each reserve. These are the 2,000-pair comparisons in Table 6, **not** the separate simulations with 4,000 pairs described above.

The [verification notes](../SUBMISSION_CHECK.md) include instructions and describe the limits of these checks. The separate comparison of two candidate rules at calibration is not verified by the Table 6 or independent validation exports.
