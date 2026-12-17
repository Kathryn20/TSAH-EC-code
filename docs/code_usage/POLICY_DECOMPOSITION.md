# Separating early locking from additional recruitment

**Exploratory supplement, not a replacement for the primary R simulation.** If locking earlier and increasing the number of concurrent controls (CCs) change together, their combined effect cannot reveal which decision mattered. This independent synthetic check holds the lock fixed while changing the recruitment rule, and evaluates estimation error separately from a weight-based shortfall.

## Reproduce

Run from the repository root, in a Python environment with NumPy and SciPy. The simulation requires a new output directory. The two checks need no simulation outputs.

    python tests/test_policy_decomposition.py
    python development/pilots/check_manuscript.py
    python development/pilots/policy_decomposition.py ../policy-4000 --replicates 4000 --jobs 6

Tested on Python 3.12.16, NumPy 2.3.5, SciPy 1.17.0. With 6 and 7 workers, both runs produced identical records and summary files here. Different numerical libraries may give slightly different floating-point results. Do not use -O. Adjusted fit retries: 0. Capped fixed increments: 0. The largest initial CC quota was 92.

- records.npy: replicate × (shift, time) × policy × measure. Outer loop: shifts 0, 0.4, 1, 2; inner loop: times 0.30, 0.50, 0.70. Policy order P, L, T, A. Measures: CC count, proxy, two shortfall indicators, positive gap, conditional error and conditional squared-error risk (unscaled). SHA-256 4e5334b2a8c6b3d42f8a69ce2a4b8c7b61316443ddc81e56ac2792270c13f3d2.
- policies.csv: all means, paired contrasts and Monte Carlo standard errors (MCSEs). Risk differences are in percentage points (pp); event probabilities are percentages. SHA-256 b8afc2645c8b8ce703362c5872f0d19bc2d90f49caffed51d1850c639512c556 (CRLF).
- run.json: seed, versions, coefficients, shifted marginal effects, reference binomial probabilities and diagnostics.

## What is held fixed?

Use x = 42 as a design input, M = 155, CC floor = 16, 70 Stage 1 baselines, 300 historical records with a 50% mixture probability, and 1,000 predictive draws. There is no selection on the realized Stage 1 responses. Within each of 4,000 independent replicate IDs, PCG64 seeded via SeedSequence([93126741, id]) shares the history, baseline forecast, initial permutation and future covariate stream. Only the Stage 2 mean of X5 moves, by 0.25 times the specified shift. No residual historical outcome drift. Fixed outcome coefficients give marginal risk differences 0.15000, 0.14976, 0.14930 and 0.14826, respectively.

| Policy | External IDs determined | Final CC quota |
|---|---|---|
| P | End of accrual | Original plan |
| L | First time both arm thresholds are met | Original plan |
| T | Same IDs as L | Increase if the updated weight ESS implies a deficit |
| A | Same IDs as L | Add 32, subject to cap M |

P and L have exactly the same participants and labels. T and A preserve the prefix and randomly insert extra CC labels into the unused suffix, which is conditionally uniform given the stopping prefix. Thus their subsequent assignment sequences and enrolled patients may differ. Each policy refits the source model at completion on the trial and its selected IDs. This is an independent implementation using Newton scores; it does not reproduce the production R separation checks or the bootstrap fallback.

The fixed increment is a **post hoc benchmark**: the earlier, separate R timing pilot averaged about 32 additional CCs at one SD and the 50% checkpoint. A is not matched by replicate, shift or timing. Do not interpret it as the best fixed rule or as a prespecified comparison.

## Two different outcomes

1. The proxy is final CC count plus reweighted external-control ESS before bootstrap fallback. Shortfall and large gap mean strictly below M and 0.90 M, respectively. Neither is a direct power or variance criterion.
2. Conditional on baselines, labels and selected IDs, integrate independent Bernoulli outcomes. For coefficients a = 1/M for experimental, −(1−omega)/n for CC and −omega times the normalized truncated weight for historical controls, conditional squared-error risk is (sum(a p) − truth)^2 + sum(a^2 p (1−p)). The mixing weight omega is capped at 0.9. Report the square root of the mean risk, **not** the mean of replicate roots. For paired RMSE MCSEs, difference the two centered risks divided by twice their respective RMSEs before taking the sample SD over IDs and dividing by sqrt(4000). No outcomes are drawn; there is no test, power or coverage result here.

At one SD and 50%, L minus P changes RMSE by +0.00077 pp (paired MCSE 0.00264), T minus L by −0.29260 pp (0.00284). T versus A: 68.461 versus 69.434 CCs, 161 versus 385 shortfalls, difference −5.60 pp (0.4674); RMSE difference +0.00151 pp (0.00184). The more severe shortfall difference is only −0.70 pp (0.1834). This is neither an equivalence test nor a claim of uniform improvement.

## How many additional controls could the trial recruit?

The number 32 plays two different roles. A fixed increase adds 32 even if the reassessment finds no deficit. A **limit** of 32 lets the team add 0 to 32 according to the reassessment. Both respect the existing maximum of M. We chose 32 for comparison with the retrospective fixed increase above, not as an optimal budget. This is a separate post hoc sensitivity analysis; the proposed trial rule is unchanged.

To reproduce it after the simulation above (or from its existing records.npy and run.json):

    python tests/test_recruitment_limit.py
    python development/pilots/recruitment_limit.py ../policy-4000

[All 12 cells](recruitment_limit.csv) are from the same 4,000 paired IDs in this experiment. They are not the 2,000 trials per cell of Table 6 or the 1,200 of the timing pilot. No archived R records are required. The table here uses the 50% checkpoint.

| Shift (SD) | Mean increase requested | 90th percentile | Requests above 32 | Below M: adaptive | Below M: limited to 32 | Below M: fixed +32 |
|---:|---:|---:|---:|---:|---:|---:|
| 0 | 3.01 | 10 | 2 | 9 | 9 | 0 |
| 0.4 | 6.60 | 18 | 26 | 349 | 349 | 29 |
| 1 | 31.03 | 50 | 1,804 | 161 | 454 | 385 |
| 2 | 79.68 | 99 | 3,994 | 849 | 3,986 | 3,986 |

The increase is the updated concurrent-control quota minus the initial quota, including zeros. The 90th percentile is the smallest integer covering at least 90% of requests (ordered observation 3,600). At 1 SD, 388 requests exceeded 50. A request above 32 is not itself a shortfall: the latter is determined after the final refit. A limit of 32 reduced the mean increase from 31.03 to 25.52 and changed the number below 155 by 293 (293 limited only, 0 adaptive only; +7.325 percentage points, paired MCSE 0.412). Counts below 139.5 changed from 43 to 84, and RMSE from 5.440 to 5.484 percentage points. Neither threshold measures power.

For each replicate the limited quota is min(T quota, initial quota + 32). Where T requests more than 32, use the entire A record; otherwise use T. This is exact for these simulations because both policies use identical data through the checkpoint, external IDs, random priorities for the remaining assignments and the same refit for a given quota. The quota decision uses only baseline information. Do not truncate the count while keeping the original weights, choose by final performance, or apply the shortcut to a different limit. A direct run of finish(min(final, plan + 32)) reproduced all seven measures exactly in all 12 cells. In the CSV, diff_pp and mcse_pp use the mean and sample SD divided by the square root of the number of pairs, respectively, of 100 times the limited-minus-adaptive shortfall indicator difference. A zero empirical MCSE means no observed discordance, not zero uncertainty. These simulations do not assess delays, a limit on the fraction of remaining allocations, or the performance of a binding cap in a particular clinical trial.

## Reference results

| Shift (SD) | Time | Rule | Mean CC | Shortfall % | Large gap % | RMSE pp | MCSE pp |
|---:|---:|:---|---:|---:|---:|---:|---:|
| 0.0 | 0.3 | P | 37.434 | 0.700 | 0.000 | 5.427 | 0.0010 |
| 0.0 | 0.3 | L | 37.434 | 2.725 | 0.100 | 5.448 | 0.0012 |
| 0.0 | 0.3 | T | 42.048 | 0.425 | 0.025 | 5.412 | 0.0010 |
| 0.0 | 0.3 | A | 69.434 | 0.075 | 0.025 | 5.239 | 0.0009 |
| 0.0 | 0.5 | P | 37.434 | 0.700 | 0.000 | 5.427 | 0.0010 |
| 0.0 | 0.5 | L | 37.434 | 1.300 | 0.000 | 5.435 | 0.0011 |
| 0.0 | 0.5 | T | 40.440 | 0.225 | 0.000 | 5.412 | 0.0009 |
| 0.0 | 0.5 | A | 69.434 | 0.000 | 0.000 | 5.230 | 0.0008 |
| 0.0 | 0.7 | P | 37.434 | 0.700 | 0.000 | 5.427 | 0.0010 |
| 0.0 | 0.7 | L | 37.434 | 1.100 | 0.025 | 5.430 | 0.0011 |
| 0.0 | 0.7 | T | 39.976 | 0.150 | 0.000 | 5.410 | 0.0008 |
| 0.0 | 0.7 | A | 69.434 | 0.000 | 0.000 | 5.226 | 0.0008 |
| 0.4 | 0.3 | P | 37.434 | 18.875 | 2.800 | 5.522 | 0.0020 |
| 0.4 | 0.3 | L | 37.434 | 22.650 | 4.175 | 5.530 | 0.0022 |
| 0.4 | 0.3 | T | 45.556 | 10.100 | 1.725 | 5.464 | 0.0020 |
| 0.4 | 0.3 | A | 69.434 | 1.025 | 0.300 | 5.300 | 0.0016 |
| 0.4 | 0.5 | P | 37.434 | 18.875 | 2.800 | 5.522 | 0.0020 |
| 0.4 | 0.5 | L | 37.434 | 20.300 | 3.275 | 5.522 | 0.0020 |
| 0.4 | 0.5 | T | 44.038 | 8.725 | 1.450 | 5.467 | 0.0018 |
| 0.4 | 0.5 | A | 69.434 | 0.725 | 0.325 | 5.294 | 0.0015 |
| 0.4 | 0.7 | P | 37.434 | 18.875 | 2.800 | 5.522 | 0.0020 |
| 0.4 | 0.7 | L | 37.434 | 19.300 | 3.025 | 5.520 | 0.0019 |
| 0.4 | 0.7 | T | 43.723 | 6.875 | 1.125 | 5.467 | 0.0016 |
| 0.4 | 0.7 | A | 69.434 | 0.625 | 0.200 | 5.293 | 0.0014 |
| 1.0 | 0.3 | P | 37.434 | 77.175 | 40.825 | 5.731 | 0.0028 |
| 1.0 | 0.3 | L | 37.434 | 78.000 | 39.750 | 5.745 | 0.0039 |
| 1.0 | 0.3 | T | 68.947 | 8.975 | 3.275 | 5.452 | 0.0029 |
| 1.0 | 0.3 | A | 69.434 | 10.925 | 3.425 | 5.450 | 0.0027 |
| 1.0 | 0.5 | P | 37.434 | 77.175 | 40.825 | 5.731 | 0.0028 |
| 1.0 | 0.5 | L | 37.434 | 76.850 | 39.475 | 5.732 | 0.0036 |
| 1.0 | 0.5 | T | 68.461 | 4.025 | 1.075 | 5.440 | 0.0020 |
| 1.0 | 0.5 | A | 69.434 | 9.625 | 1.775 | 5.438 | 0.0023 |
| 1.0 | 0.7 | P | 37.434 | 77.175 | 40.825 | 5.731 | 0.0028 |
| 1.0 | 0.7 | L | 37.434 | 76.950 | 40.700 | 5.731 | 0.0031 |
| 1.0 | 0.7 | T | 68.771 | 1.950 | 0.525 | 5.435 | 0.0016 |
| 1.0 | 0.7 | A | 69.434 | 10.025 | 1.450 | 5.438 | 0.0021 |
| 2.0 | 0.3 | P | 37.434 | 100.000 | 100.000 | 6.875 | 0.0078 |
| 2.0 | 0.3 | L | 37.434 | 100.000 | 100.000 | 6.793 | 0.0075 |
| 2.0 | 0.3 | T | 117.311 | 23.450 | 1.700 | 5.508 | 0.0016 |
| 2.0 | 0.3 | A | 69.434 | 99.450 | 94.100 | 6.087 | 0.0041 |
| 2.0 | 0.5 | P | 37.434 | 100.000 | 100.000 | 6.875 | 0.0078 |
| 2.0 | 0.5 | L | 37.434 | 100.000 | 100.000 | 6.835 | 0.0076 |
| 2.0 | 0.5 | T | 117.116 | 21.225 | 0.300 | 5.519 | 0.0012 |
| 2.0 | 0.5 | A | 69.434 | 99.650 | 95.250 | 6.109 | 0.0041 |
| 2.0 | 0.7 | P | 37.434 | 100.000 | 100.000 | 6.875 | 0.0078 |
| 2.0 | 0.7 | L | 37.434 | 100.000 | 100.000 | 6.857 | 0.0077 |
| 2.0 | 0.7 | T | 116.949 | 19.000 | 0.100 | 5.527 | 0.0010 |
| 2.0 | 0.7 | A | 69.434 | 99.700 | 95.675 | 6.123 | 0.0041 |

## Independent checks of the manuscript

The arithmetic script integrates the beta posterior comparison using a beta-binomial CDF, enumerates the 40 threshold pairs and the randomized reference calculation, and checks the reported binomial counts. At lower grid bound 155, 35 distinct maps yield two passing rules. For (0.91, 0.50), x = 36 gives 162 and x = 37–49 gives 155. The count checks do **not** regenerate the authors' primary outcomes or bootstrap analyses.

The timing screen reads the post-Stage 1 panel of [example.csv](../../development/planner/example.csv). Within each fixed pool and forecast, compute one-sided exact binomial upper bounds using 0.05/24 per bound (two events × three times × four shifts), retaining all 24 even for a subset of shifts. These bounds cover simulation error within a pool, not across pools or over uncertainty in the assumed patient populations. Both event maxima must be at most 10% in this illustrative retrospective exercise. For shifts through 1 SD, P10 admits no time, P50 only 50%, and P90 both 50% and 70%. Including 2 SD excludes all candidates. A failed screen calls for reconsidering the design and validating on fresh simulations, not choosing a time after observing trial outcomes. See [the fixed-history design](FIXED_HISTORY.md) for the original panels.
