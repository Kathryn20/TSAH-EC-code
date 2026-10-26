# Integration/engineering tests on fixed fixtures, not an outer simulation study.
source("R/load_fixed_input_prototype.R")

run_fixed_input_prototype_tests <- function() {
  n <- 0L
  check <- function(...) { stopifnot(...); n <<- n + 1L }
  expect_error <- function(expr) {
    e <- tryCatch(force(expr), error = identity)
    check(inherits(e, "error"), !inherits(e, "tsah_numerical_failure"))
    e
  }
  cfg <- prototype_config(B = 5L, B_boot = 8L)
  check(cfg$x == 30L, cfg$M == 52L, cfg$target_status == "not_calibrated")
  for (name in c("r_L", "p0", "M", "n_cc_cap", "quantile_type")) {
    bad <- cfg; bad[[name]] <- c(1, 2)
    expect_error(validate_prototype_config(bad))
  }
  bad <- cfg; bad$glm_control$unexpected <- TRUE
  expect_error(validate_prototype_config(bad))
  bad <- cfg; bad$p0 <- 1
  expect_error(validate_prototype_config(bad))

  set.seed(9871)
  state <- .Random.seed
  kind <- RNGkind()
  streams <- make_prototype_streams(cfg$seed)
  check(identical(.Random.seed, state), identical(RNGkind(), kind),
        length(streams) == 10L,
        !anyDuplicated(vapply(streams, paste, character(1), collapse = ",")))
  first <- with_prototype_rng(streams$trial_outcomes, runif(10))
  second <- with_prototype_rng(streams$trial_outcomes, runif(10))
  check(identical(first, second), identical(.Random.seed, state), identical(RNGkind(), kind))
  expect_error(with_prototype_rng(streams$trial_outcomes, stop("deliberate test error")))
  check(identical(.Random.seed, state), identical(RNGkind(), kind))
  bad_stream <- streams$trial_outcomes; bad_stream[2] <- .5
  expect_error(with_prototype_rng(bad_stream, runif(1)))
  bad_stream <- streams$trial_outcomes; bad_stream[1] <- 1L
  expect_error(with_prototype_rng(bad_stream, runif(1)))

  # A hidden Box-Muller cache cannot be reconstructed from .Random.seed.
  # Reject before mutation and verify the next cached normal is preserved.
  old_kind <- RNGkind(); old_state <- .Random.seed
  RNGkind("Mersenne-Twister", "Box-Muller", "Rejection")
  set.seed(813); expected <- rnorm(2)[2]
  set.seed(813); invisible(rnorm(1)); cached_state <- .Random.seed
  expect_error(make_prototype_streams(cfg$seed))
  expect_error(with_prototype_rng(streams$trial_outcomes, rnorm(1)))
  check(identical(.Random.seed, cached_state), identical(rnorm(1), expected))
  do.call(RNGkind, as.list(old_kind)); assign(".Random.seed", old_state, .GlobalEnv)

  expect_error(run_fixed_input_replicate(cfg, list(cc_bootstrap = TRUE)))
  set.seed(1635); state <- .Random.seed; kind <- RNGkind()
  result <- run_fixed_input_replicate(cfg)
  replay <- run_fixed_input_replicate(cfg)
  check(result$run_status == "completed", !is.na(result$analysis$phi2),
        result$analysis$phi2 %in% c(0L, 1L))
  check(identical(state, .Random.seed), identical(kind, RNGkind()),
        identical(result$outcomes, replay$outcomes),
        identical(result$analysis$bootstrap, replay$analysis$bootstrap),
        identical(result$analysis$estimate, replay$analysis$estimate))
  trial <- result$implementation$trial
  op <- result$implementation$operation
  check(!"Y" %in% names(trial), sum(trial$arm == "E") == 52L,
        sum(trial$arm == "CC") == op$n_cc_final,
        op$n_cc_final >= result$plan$n_cc_plan, op$n_cc_final <= cfg$M)
  hits <- which(cumsum(trial$arm == "E") >= ceiling(cfg$kappa * cfg$M) &
                  cumsum(trial$arm == "CC") >= ceiling(cfg$kappa * result$plan$n_cc_plan))
  check(min(hits) == op$n_e + op$n_cc,
        identical(result$implementation$locked_ec$id, op$screened_ids),
        identical(result$analysis$locked_ids, op$screened_ids),
        !anyDuplicated(op$screened_ids))
  events <- vapply(result$audit$events, `[[`, character(1), "event")
  check(match("ec_locked", events) < match("generated_after_recruitment_and_lock", events),
        tail(events, 1) == "completed")
  cfg_more <- cfg; cfg_more$B_boot <- 9L
  more <- run_fixed_input_replicate(cfg_more)
  check(identical(result$data, more$data), identical(result$plan$draws, more$plan$draws),
        identical(result$implementation$trial, more$implementation$trial),
        identical(result$implementation$locked_ec$id, more$implementation$locked_ec$id))

  # Exercise whole-pipeline fallback with the SAME supplied fixture and streams.
  terminal <- run_fixed_input_replicate(cfg,
    list(final_weights = TRUE, cc_bootstrap = TRUE), test_mode = TRUE)
  check(terminal$run_status == "completed", terminal$analysis$phi2 == 0L,
        terminal$analysis$analysis_status == "no_valid_inference",
        !terminal$analysis$ci_available, is.na(terminal$analysis$p_one_sided),
        is.na(terminal$analysis$ess_final))
  check(identical(result$implementation$trial, terminal$implementation$trial),
        identical(result$implementation$locked_ec$id, terminal$analysis$locked_ids))
  cfg_empty <- cfg; cfg_empty$n_H <- 0L
  empty <- run_fixed_input_replicate(cfg_empty)
  check(empty$plan$planning_ess == 0, empty$plan$n_cc_plan == 52L,
        sum(empty$outcomes$trial$arm == "CC") == 52L,
        empty$analysis$analysis_status == "cc_only", empty$analysis$omega_ec == 0,
        is.na(empty$analysis$ess_final), nrow(empty$implementation$locked_ec) == 0)

  # A programming error is not a statistical non-rejection. Its same-seed
  # recovery record must contain the inputs, streams and completed snapshots.
  isolated <- new.env(parent = environment(run_fixed_input_replicate))
  isolated$analyze_stage2 <- function(...) stop("injected programming defect", call. = FALSE)
  f <- run_fixed_input_replicate; environment(f) <- isolated
  failure_dir <- tempfile("prototype_failure_test_")
  e <- expect_error(f(cfg, failure_dir = failure_dir))
  files <- list.files(failure_dir, full.names = TRUE)
  check(grepl("injected programming defect", conditionMessage(e)), length(files) == 1L)
  snapshot <- readRDS(files[1])
  check(snapshot$run_status == "execution_error", identical(snapshot$config, cfg),
        identical(snapshot$streams, result$streams),
        !"analysis" %in% names(snapshot$completed_context),
        identical(snapshot$completed_context$outcomes, result$outcomes))

  # Completed audit packets are independently reloadable and hash checked.
  out <- tempfile("prototype_packet_test_")
  paths <- write_replicate_audit(result, out)
  saved <- readRDS(paths$replicate)
  summary <- jsonlite::read_json(paths$summary, simplifyVector = TRUE)
  check(identical(saved$outcomes, result$outcomes), summary$x == 30L,
        summary$M == 52L, summary$run_status == "completed")
  manifest <- read.csv(file.path(out, "artifact_manifest.csv"))
  check("README.md" %in% manifest$file, !"artifact_manifest.csv" %in% manifest$file,
        identical(unname(tools::md5sum(file.path(out, manifest$file))), manifest$md5))
  expect_error(write_replicate_audit(result, out))
  # A CC-only overwrite must not leave a prior hybrid balance artifact behind.
  check(file.exists(file.path(out, "final_balance.csv")))
  write_replicate_audit(empty, out, overwrite = TRUE)
  manifest <- read.csv(file.path(out, "artifact_manifest.csv"))
  check(!file.exists(file.path(out, "final_balance.csv")),
        identical(unname(tools::md5sum(file.path(out, manifest$file))), manifest$md5))
  unlink(c(out, failure_dir), recursive = TRUE)
  cat("Fixed-input prototype integration tests passed:", n, "checks.\n")
  invisible(n)
}
run_fixed_input_prototype_tests()
