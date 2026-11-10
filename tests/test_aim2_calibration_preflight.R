# Configuration review only; no predictive draws or complete trials.
source("user/aim2_calibration.R")
scratch <- tempfile("aim2_preflight_")
stopifnot(dir.create(scratch))
set.seed(42)
rng <- .Random.seed
cfg <- aim2_calibration_config(file.path(scratch, "review"),
  calibration_seed = 202611101L, rng_registry_dir = scratch)
stopifnot(cfg$n_S == 70L, cfg$n_H == 300L,
          identical(cfg$control_prior, c(4.5, 5.5)))
review <- review_aim2_calibration(cfg)
stopifnot(identical(review$ready_for_formal_calibration, FALSE),
          review$calibration_trials == 0L, review$validation_trials == 0L,
          identical(list.files(cfg$output_dir), c("configuration.csv", "readiness.csv")),
          identical(.Random.seed, rng),
          inherits(tryCatch(review_aim2_calibration(cfg), error = identity), "error"))
cat("PASS: flat configuration review, previous seed argument and existing-output protection.\n")
