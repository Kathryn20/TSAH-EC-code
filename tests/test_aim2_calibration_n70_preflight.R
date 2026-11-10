# Run from the project root. Checks configuration and writes only review CSVs.
source("user/aim2_calibration_n70.R")
scratch <- tempfile("aim2_n70_preflight_")
stopifnot(dir.create(scratch))
output <- file.path(scratch, "review")
set.seed(42)
rng <- .Random.seed
namespaces <- sort(loadedNamespaces())

cfg <- aim2_n70_calibration_config(output, 202611101L, scratch)
stopifnot(!file.exists(output), identical(cfg$stage1, list(n_S = 70L, r_L = 20L, r_U = 50L)),
          identical(cfg$scenarios$n_H, 300L), identical(cfg$planning$control_prior, c(4.5, 5.5)),
          identical(cfg$exploratory_reference$floor_grid, 100:200),
          cfg$exploratory_reference$null_max == .05, cfg$formal_reference_screen$null_max == .10,
          cfg$calibration$R_per_rule_per_scenario == 2000L,
          cfg$independent_validation$R_per_scenario == 5000L,
          cfg$calibration$B == 1000L, cfg$calibration$B_boot == 1000L)

modified <- cfg
modified$scenarios$n_H <- 230L
stopifnot(inherits(tryCatch(review_aim2_n70_calibration(modified), error = identity), "error"),
          !file.exists(output))
review <- review_aim2_n70_calibration(cfg)
stopifnot(identical(review$ready_for_formal_calibration, FALSE),
          identical(review$calibration_trials, 0L), identical(review$validation_trials, 0L),
          identical(list.files(output), c("configuration.csv", "readiness.csv")),
          "blocked_legacy_profile" %in% review$readiness$status,
          "not_checked" %in% review$readiness$status,
          inherits(tryCatch(review_aim2_n70_calibration(cfg), error = identity), "error"),
          identical(.Random.seed, rng), identical(sort(loadedNamespaces()), namespaces))
cat("PASS: n70 review preserves RNG, rejects changed settings and protects existing outputs.\n")
