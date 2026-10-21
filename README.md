# TSAH-EC-code

Code and simulations for the Two-Stage Adaptive Hybrid with External Controls (TSAH-EC) design.

## Design overview

Adapted from Section 2 (Design Overview) of the Overleaf manuscript.

TSAH-EC is a seamless two-stage trial organized into three design modules. The clinical stages describe patient enrollment: Stage 1 is a single-arm experimental cohort, and Stage 2, if reached, is a hybrid randomized controlled trial (RCT). The modules describe when evidence is generated, when the Stage 2 plan is selected, and when that plan is executed and analyzed. Before trial initiation, the historical source, external-control (EC) selection and use rules, recruitment adaptations, and final analysis are prespecified. ECs therefore inform the design prospectively rather than being added after outcomes are examined.

### Module 1: Stage 1 evidence and interim decision

Stage 1 enrolls $n_S$ experimental patients and applies the prespecified response-count rule. The trial stops for futility, stops with a benchmark-based early positive program decision, or continues to Stage 2 planning. If the trial continues, the observed number of Stage 1 responders and baseline covariates inform Module 2.

### Module 2: Post-continuation Stage 2 design planning

Module 2 occurs after the Stage 1 lock and before Stage 2 enrollment. The observed number of Stage 1 responders is first used to select and fix $M$, which defines both the Stage 2 experimental enrollment target and the control-information target. Effective EC information is then predicted to determine the initial randomized concurrent-control (CC) target, $n_{CC}^{\mathrm{plan}}$. The resulting $M:n_{CC}^{\mathrm{plan}}$ ratio defines the initial concealed Stage 2 allocation plan.

### Module 3: Stage 2 hybrid RCT implementation and confirmation

Stage 2 begins under the initial allocation plan. At the prespecified enrollment fraction $\kappa$, an outcome-blind reassessment uses baseline data from accrued experimental (E) and CC patients to lock the unique EC set and determine whether a one-way capped CC top-up is needed. Enrollment continues to $n_E=M$ and $n_{CC}=n_{CC}^{\mathrm{final}}$, followed by follow-up and database lock.

After database lock, the final analysis combines randomized CCs with locked ECs reweighted toward the complete Stage 2 randomized population to estimate the primary average treatment effect (ATE) risk difference. If no ECs were locked or EC use is ruled out under the prespecified criteria, the analysis uses randomized CCs alone.

## Exploratory R example: Stage 2 target-size planning

This example implements the planning probabilities in manuscript Section 4.1 and Supplement S1, with the user-selected control prior changed to **Beta(0.45, 0.55)**. Its mean is 0.45 and its concentration is **k = 1**; it is a broad, U-shaped prior, not a prior concentrated near 0.45. The experimental prior remains Beta(1,1).

The fixed input is `n_S = 49`, `x = 30`. Working thresholds are `eta = 0.95`, `theta_U = 0.55`, and `theta_L = 0.10`; every integer candidate from 1 through 150 is evaluated, with no grid expansion. These settings have not undergone complete-design calibration and do not establish error control or power.

Files:

- `R/target_size_planning.R`: beta-binomial predictive masses, PoP, PreP, configurable experimental/control priors, and target selection with optional prespecified expansion. Integer experimental posterior shapes use a finite beta-function sum; noninteger shapes use adaptive integration.
- `R/section4_calibration.R`: all-continuation-path target mapping and Section 4.2 probability aggregation from supplied full-Stage-2 q0/q1 values. Missing q values return pending calibration, not a calibrated M.
- `docs/section4_review.md`: manuscript-to-code correspondence and remaining calibration dependencies.
- `examples/fixed_input_target_size.R`: runnable example and alternative working-threshold summaries.
- `tests/validate_target_size_planning.R`: independent numerical integration checks and input/threshold checks.
- `results/target_size_example/`: candidate-level PreP and run summary with configuration, source checksums, and R session information.

Run from the repository root using base R; no extra R packages are needed:

```sh
Rscript tests/validate_target_size_planning.R
Rscript examples/fixed_input_target_size.R
```

On the current Mac, use `/opt/homebrew/bin/Rscript` explicitly: the older `/usr/local/bin/Rscript` is incompatible with this machine and shadows the native Homebrew installation.

| Candidate m | PreP (eta = 0.95) |
|---:|---:|
| 20 | 0.4987505 |
| 40 | 0.5294207 |
| 60 | 0.5451554 |
| 70 | 0.5495800 |
| 71 | 0.5502377 |
| 80 | 0.5539032 |
| 100 | 0.5606521 |
| 120 | 0.5658150 |
| 150 | 0.5713238 |

At working `theta_U = 0.55`, the smallest qualifying candidate is **M = 71**. Every candidate from 1 through 70 fails the threshold. At alternative working `theta_U = 0.50`, the smallest qualifying candidate is 21; at `theta_U = 0.60`, there is no qualifying candidate within 1:150 and `M = 0` records this status, not a proposed enrollment size. The earlier 80:150 search returned the lower bound 80 at theta_U = 0.55 because it excluded smaller candidates. Numerical failures raise errors and are not treated as zero PreP. Candidate-level PreP need not be monotone.

The single-count example accepts a supplied Stage 1 count. Section 4.2 target maps and aggregation equations are implemented separately, but complete-design probability estimation and validated design selection remain pending. Stage 1 trial generation, EC planning, Stage 2 conduct, and final ATE inference are not implemented here. The R implementation passed independent adaptive-integration checks; the displayed values also agree with a separate Python quadrature calculation to the shown precision.
