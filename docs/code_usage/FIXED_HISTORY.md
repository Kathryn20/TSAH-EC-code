# A fixed historical database: operational sensitivity analysis

A planning aid for **simulation**, not software for live randomization. This extension depends on the paired pilot in LOCK_TIMING.md. It changes no existing files or trial algorithms. Use from the root of the full checkout at e23bf8fa46ea4e7281d20f2f919ba22f010560fe after adding the new files. See LOCK_TIMING.md for dependencies. Tested with R 4.5.0.

## Run, inspect, reproduce

    Rscript --vanilla tests/test_fixed_history.R
    Rscript --vanilla development/pilots/example_fixed_history.R
    Rscript --vanilla development/pilots/run_fixed_history.R ../fh-data 400 8 cached
    Rscript --vanilla development/pilots/report_fixed_history.R ../fh-data ../fh-report
    Rscript --vanilla development/pilots/example_fixed_history.R ../fh-report/cells.csv
    Rscript --vanilla development/pilots/check_fixed_quota.R ../fh-data ../fh-quota

The first demo uses three reference paths to test installation, not to estimate risk. For a clean rerun use new directories with existing parents. Use one core on Windows. The full runner takes output, N, cores, optional engine (default reference) and optional CSVs of previously reserved RNG states named rng_state. In the worked panel we also supplied the earlier 1,200-path pilot's rng_schedule.csv. This extra file checks exact start-state overlap; it does not change simulated draws. The five standard registry files in the checkout are required. Duplicate-state checks do not test all possible overlaps or private schedules. Reruns, partial chunks and saved checks are not independent data. Use only a completed paired_records.csv. Summary rates are fractions. See run.json, source_md5.csv and session.txt for provenance.

## Design questions

1. For a fixed eligible source, how variable is the Stage 1 commitment and what happens next? In **pre**, only the historical frame is fixed. Stage 1 baselines and predictive draws vary; x=42 and M=155 are supplied, not recomputed. This is not sampling the joint pathway conditional on a Stage 1 response count.
2. For an already observed baseline cohort and a given forecast, how much room is left to revise allocation? In **post**, one shared synthetic Stage 1 cohort (70 rows) is also fixed; one prediction bank per history is frozen. Future patients and allocation order vary. Comparing pre and post does not estimate a general effect of fixing Stage 1.
3. Does initial quota alone explain cross-pool differences? check_fixed_quota.R is a **post hoc** probe at +1 SD. It replaces only the starting commitment by 44 for every history (P50's value); the recorded historical forecasts are deliberately not used for that quota. Identical candidate and allocation streams give the same pre-lock assignments. The original P50 trajectory is checked. This is not a recommended quota.

We drew 101 synthetic histories of size 300 from the original 50:50 mixture. P10, P50 and P90 are ranks 11, 51 and 91 by the mean posterior probability of membership in the trial-aligned component given X, using known synthetic densities at zero shift. This ranking uses neither outcome nor latent label. It is not a measure of ESS, a risk quantile, a comparison after the shift or a clinical comparability check. Do not apply this artificial ranking to a real database. The supplied design uses 400 independent replicate IDs with paired common baseline, forecast (when applicable) and allocation streams. Different quota lengths can produce different actual assignments. Each ID contributes 72 rows: 3 pools, 2 conditioning contexts, 4 shifts and 3 timings. The shifts add 0, .10, .25 or .50 to all Stage 2 X5 values (0, .4, 1 or 2 baseline SDs). No time-varying case mix or endpoints are generated.

## Metrics and limits

Both arms must reach their own ceiling-rounded fraction of the initial target. The other arm may overshoot. Initial experimental target M=155; initial CC is max(16, ceiling(155 - predictive median EC ESS)), using 1,000 draws. At the checkpoint, lock EC IDs, reassess ESS and hold or increase the CC target within [initial CC, M]. I_X = final CC + Kish EC ESS after a final source refit on completed Stage 2 and locked ECs only. There is no reselection at that refit. Planning-only keeps the quota and screens at completion. Its comparison with reassessment changes screening time as well as recruitment. Do not attribute their entire difference to top-up. The supplied review is synthetic, not a clinical review.

- P_I_below_M is the proportion below the proxy target. mean_shortfall averages max(M - I_X, 0) over all paths. Estimate both; they need not move together. final_CC is a mean; p90_extra_CC is an empirical upper quantile, not a bound.
- For an acceptable remaining CC:E ratio a:b, capacity = floor(a * remaining_E / b). Before top-up there are planned_CC - CC_at_lock control slots left. headroom counts additional CC slots that fit, truncated at zero. excess counts remaining CC above capacity, prior_excess isolates the pre-existing part, and new_breach indicates a newly exceeded limit. No cap is imposed. over_limit is strictly above it among paths with remaining assignments. This does not measure accrual time, actual failure or compliance.
- paired_timing.csv = later minus earlier within the same history and circumstance. paired_panels.csv uses the named left-minus-right comparison. MCSE uses the empirical SD across independent IDs divided by sqrt(n), pairing before computing differences. No observed events does not imply no risk. MCSE does not account for misspecification or database selection.
- fh_screen takes one complete fixed panel. For shortfall and over-limit counts it uses one-sided binomial upper bounds at tail alpha/(2 * number of cells), i.e. Bonferroni across both events, all timings and all shifts supplied in **that panel only**. Requires independent paths and all paths active at lock. Ties at the tolerance pass. It returns all qualifying timings or none, never an optimum. Repeatedly choosing a panel or tolerances after seeing outcomes invalidates a prospective interpretation. The demonstration's .10/.10 and shift sets are retrospective illustrations, NOT protocol standards. A future study should choose tolerances, credible shifts, ratio and decision rule in advance, then validate independently. This screen does not assess efficacy, power, type I error, comparability, or real-world feasibility.

## A local, aggregate-only interface

    source("R/load_aim1.R")
    source("development/pilots/lock_timing.R")
    source("development/pilots/lock_timing_summary.R")
    source("development/pilots/fixed_history.R")
    source("development/pilots/fixed_planning.R")
    require_prototype_dependencies()
    cfg <- lt_config()
    bank <- fh_catalog(cfg)
    draw <- function(n,stage) .prototype_draw_baselines(n,stage)
    result <- fh_plan(history=bank$historical$P50, stage1=bank$stage1,
                      draw=draw, cfg=cfg, n=50L, shifts=c(0,.4,1),
                      kappas=c(.3,.5,.7), limit=c(1L,1L), engine="reference")
    result$settings
    result$cells
    result$contrasts
    fh_screen(result$cells, short_limit=.10, allocation_limit=.10)$by_timing

This small run illustrates syntax; choose n by precision. Set stage1=NULL for pre. The default seeds are for examples only. Supply distinct study-specific seed and forecast_seed and pass known start states (colon-separated) to reserved. If M is changed, set n_cc_cap equal to M. Updating M does not recalibrate a treatment test. Unit is the X5 increment per SD, default .25. A user-specified draw(n,stage) must return n unshifted baseline rows (stage "S1" or "T") and respect the RNG state; the wrapper applies the X5 shift. Preserve ordering to model a specific recruitment process. Limit c(2,1) permits twice as many remaining CCs as remaining experimental assignments.

All frames must contain exactly id (distinct nonempty character tokens across sources) and X1 through X6 (finite numeric; X1-X3 binary). Do not supply outcomes, identifiers from patients, or arbitrary recodings of unmatched clinical covariates. The examples are synthetic. Before any project-specific use, review source eligibility, harmonization, the source model and generator locally. A different schema requires development and validation. The interface returns aggregates only. The full runner exports synthetic row-level examples; do not substitute private frames in that runner.

The reference engine uses repository prediction and source fitting. For simulation speed, cached reuses the prior pilot's predictive score calculations and attempts a standard logistic fit for the fixed design. It checks full rank, conditioning, warnings and a numerical nonseparation certificate (a residual orthogonal to the design, positive on trial and negative on history), otherwise delegates to the repository solver. Fits are scoped locally. The checks do not establish equivalence for arbitrary inputs. Use reference for new settings and audit a sample before accelerating. See tests/test_fixed_history.R for invariants.
