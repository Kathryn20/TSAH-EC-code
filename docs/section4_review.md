# Section 4 implementation for review

> **Historical implementation review.** Parameters and status below belong to the recorded manuscript versions. Use the [current user guide](../user/README.md) and [Aim 2 manual](code_usage/AIM2_PACKAGE_USER_MANUAL_EN.md) for the maintained workflow.

The latest batch-2 review is based on remote Overleaf commit `df9e585`.
See [DESIGN_BATCH2_REVIEW_ZH.md](DESIGN_BATCH2_REVIEW_ZH.md) for the current
working settings and strict no-expansion planning-map interfaces.
The helper implementation described below is retained for compatibility.
The earlier fixed-input prototype and audit retain their original `254281e`
provenance in `FIXED_INPUT_PROTOTYPE_SPEC.md` and
`PROTOTYPE_FUNCTION_GUIDE_ZH.md`; they are not relabelled as current-design results.
The manuscript was not edited during either prototype or batch-2 work.

## Section 4.1

`predictive_probability()` now accepts both `experimental_prior` and
`control_prior`. Both contain two positive beta shape parameters. The
experimental posterior uses Stage 1 plus hypothetical Stage 2 responses;
the reference control posterior uses hypothetical Stage 2 responses only.
Neither historical outcomes nor the generating-scenario p0/p1 update these priors.

`posterior_superiority()` uses the stable finite beta-function sum when the
experimental first shape is integer, and adaptive integration otherwise.
Noninteger priors such as Beta(0.60,0.40) are supported. The existing default
experimental Beta(1,1) and exploratory example remain unchanged.

## Section 4.2 target-size rule

`select_target_size()` evaluates the supplied candidate grid and selects the
smallest candidate with PreP >= theta_U. Only if no initial candidate qualifies
does an explicitly supplied `M_cap` permit expansion, using every integer
above the initial maximum up to the cap. No implicit expansion occurs.
If none qualifies, M=0; max PreP over ALL searched candidates, not the last
candidate, distinguishes post-continuation futility from search infeasibility.
theta_L labels these failures and does not change the selected target.

`build_target_map()` applies that same rule to every integer r_L < x < r_U.
It returns the full mapping and each path's search trace. Stage 1 boundaries
and priors must be supplied explicitly; no conflicting old/new scientific
parameter configuration is silently adopted.

## Section 4.2 calibration equations

`evaluate_target_map()` implements the manuscript's exact Stage 1 binomial
contributions and path-weighted alpha2/beta2 equations. Inputs p0/p1 define
reference generating risks, not the planning priors. alpha_star is recorded
separately from c0/c1. Each q0/q1 row must match the path's x and M; M=0
paths have q0=q1=0 and remain in the beta2 calculation.

The q table must come from evaluation of the complete prespecified Stage 2
procedure at the stated alpha_star, with the proper conditioning on Stage 1
data. It is NOT PreP and is NOT the old pooled Stage 1+2 Wald rejection rate.
Caller-provided provenance records its origin, but does not certify it.
Without q the result is `pending_stage2_probabilities`, with admissible=NA.
No final calibrated design or numeric final M is claimed by that result.

With exact supplied probabilities the function assesses P_pos0 <= c0 and
P_pos1 >= c1. If q values are simulation estimates, Monte Carlo uncertainty
and unresolved decisions must be assessed separately before declaring a
validated design. No threshold search, optimal-design ranking, q estimation,
or independent complete-design validation is fabricated here.

## Run and review

From the repository root, source `R/planning_helpers.R` before
`R/target_size_planning.R`. Run:

```sh
/opt/homebrew/bin/Rscript tests/validate_target_size_planning.R
/opt/homebrew/bin/Rscript tests/validate_section4.R
/opt/homebrew/bin/Rscript examples/fixed_input_target_size.R
```

The tiny synthetic q values in the validation script check only algebra,
missing-path handling and M=0 behavior; they are not scientific results.

The optional expansion interface remains in this older planning helper and its
tests. The current candidate search uses its explicitly supplied grid without
expansion. The fixed-input prototype accepts M=52 as a debugging input and does
not silently rerun or bypass formal design calibration.

The fixed-input example remains an exploratory check (n_S=49, x=30,
experimental Beta(1,1), control Beta(0.45,0.55), eta=.95, theta_U=.55,
grid 1:150). Its M=71 is not a calibrated final target.
