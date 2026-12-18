# TSAH-EC recruitment planner

**Question:** when would the available trial baselines support a useful correction, and how many assignments would remain to implement it? Compare three prespecified timings, not a stopping-time optimizer.

## Start locally

Download the full review branch and set the R working directory to the repository root (the directory that contains R, tests and development). Use a fresh R session:

    install.packages("shiny")  # once, if needed
    shiny::runApp("development/planner", host="127.0.0.1", launch.browser=TRUE)

For the optional **New simulation** mode, install the project's dependencies first, then restart the app:

    install.packages(c("brglm2", "detectseparation", "jsonlite"))

The app reads the included 72 synthetic summary rows. It does not read or upload individual patient data and does not deploy an online service. The self-contained worked example needs Shiny; new runs also require the repository's R and development/pilots folders. Use the local fh_plan interface in [FIXED_HISTORY.md](../../docs/code_usage/FIXED_HISTORY.md) for a different approved baseline source or generator. This is not software for actual patient assignment.

## A five-minute walkthrough

1. Start with **P50 / Same cohort & forecast**. Include 0, 0.4 and 1 SD. Use a 1:1 flag with example risk tolerances of 10% each. For the 50% lock the largest shortfall and allocation upper bounds are 8.81% and 4.08%. Only this timing passes that illustrative screen.
2. In the +1 SD rows, compare the 50% and 70% locks. Mean final CCs change from 71.07 to 72.05. Shortfalls change from 20 to 14 of 400, but paths requiring a CC majority change from 6 to 143. Compare risk and mean gap, not just sample size.
3. Switch to **above 2:1**: only 2 of 400 paths at 70% and +1 SD exceed it. This changes the reported criterion, not the allocation rule, the trial, or the proxy.
4. Restore 1:1 and include +2 SD. None of the three timings passes. Review the limiting scenarios and simulation precision; no timing passing need not mean that every possible design is infeasible.
5. Try another pool or redraw Stage 1 baselines. Export a CSV with the current settings, event counts, rates, upper bounds, and the two levels of screening. Rates are proportions in the file, percentages on screen.
6. To explore another experimental target, initial floor or predictive quantile, choose **New simulation** and click **Run simulation**. The prior simulation is hidden after those controls change. The four shifts are always simulated, then screened interactively. This local, synchronous calculation takes time. Try 10 paths only for a smoke test; the example already has 400. Reusing seeds gives paired or overlapping inputs, not new evidence. Do not mix exploratory streams with production.

## What is held fixed

Both modes use the same historical catalog and fixed-input framework as the [fixed-history pilot](../../docs/code_usage/FIXED_HISTORY.md). The initial experimental target is supplied, not derived from a fresh first-stage outcome. The CC floor is a percentage of M. The predictive percentile selects the EC credit. The randomization schedule pauses when both arms reach their own ceiling-rounded threshold. Shortfall and the remaining allocation flags are operational diagnostics, not efficacy endpoints. The planning-only comparison also changes EC screening time. The two risk tolerances were chosen for illustration after simulation, not specified in the study protocol.

The chart and table use observed rates; the screen uses simultaneous one-sided upper bounds within the selected panel. Changing the set of shifts also changes the number of bounds. Each path is counted once per cell and all paths must have remaining assignments for screening. The screen accounts for simulation noise, not uncertainty in the generator or post hoc selection across panels. Do not interpret a pass as power, comparability, recruitment success or a clinical recommendation.

## Checks

From the repository root:

    Rscript --vanilla tests/test_fixed_history.R
    Rscript --vanilla tests/test_recruitment_planner.R
    Rscript --vanilla development/planner/build_example.R ../fh-data ../example-check.csv

The third command is optional and expects the complete 400-path cached pilot described in FIXED_HISTORY.md, with a fresh output path. It exports no individual rows. Compare the re-created file with example.csv. The tests use Shiny testServer for reactive changes and download contents, and a small new simulation when dependencies are installed. No external connections are needed to run the installed app.
