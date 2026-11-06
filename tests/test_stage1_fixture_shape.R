# Deterministic Stage 1 fixture-input checks only. No RNG, DGP, complete trial,
# recruitment or bootstrap is executed; the scenario below is a local formula
# fixture, never a simulation scenario or evidence of a calibrated design.
source("R/common/runtime_support.R", local = FALSE)
source("R/design/design_config.R", local = FALSE)
source("R/simulation/simulate_complete_trial.R", local = FALSE)

run_stage1_fixture_shape_tests <- function() {
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Stage1-fixture-shape check failed: ", label, call. = FALSE)
  }
  rejects <- function(expr) {
    caught <- tryCatch({ force(expr); NULL }, error = identity)
    inherits(caught, "error") && !inherits(caught, "tsah_numerical_failure")
  }
  had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  previous_seed <- if (had_seed) get(".Random.seed", envir = .GlobalEnv) else NULL
  previous_kind <- RNGkind()
  n_S <- 4L
  baseline <- data.frame(id = sprintf("S1_shape_%02d", seq_len(n_S)),
    X1 = c(0, 1, 0, 1), X2 = c(1, 0, 1, 0), X3 = c(0, 0, 1, 1),
    X4 = c(-5, -4.9, -5.1, -5), X5 = c(0, .1, -.1, .2),
    X6 = c(.1, -.1, .2, -.2), stringsAsFactors = FALSE)
  scenario <- list(truth = list(beta0 = -.2, betaT = .4,
    beta_X = c(.02, .12, -.15, -.02, .28, -.08)))
  probability <- stats::plogis(scenario$truth$beta0 + scenario$truth$betaT +
    drop(as.matrix(baseline[paste0("X", 1:6)]) %*% scenario$truth$beta_X))

  # Directly construct malformed data-frame columns so the fixture guard, rather
  # than data.frame assignment/recycling, is what must reject each bad Y shape.
  with_y <- function(y) {
    structure(c(unclass(baseline), list(Y = y)),
      row.names = attr(baseline, "row.names"), class = "data.frame")
  }
  for (y in list(c(0L, 1L, 0L, 1L), c(0, 1, 0, 1))) {
    input <- with_y(y)
    input$response_probability <- probability
    before <- serialize(input, NULL, version = 3L)
    actual <- .complete_trial_stage1_fixture(input, n_S, scenario)
    check(identical(actual, input), "valid integer/double Y and supplied data preserved exactly")
    check(identical(before, serialize(input, NULL, version = 3L)),
      "valid input object not modified")
    check(identical(actual$Y, y), "Y type and values not coerced")
    without_probability <- with_y(y)
    actual <- .complete_trial_stage1_fixture(without_probability, n_S, scenario)
    check(identical(actual[names(without_probability)], without_probability) &&
      identical(actual$response_probability, probability),
      "only the existing deterministic response-probability field is added")
  }

  bad_Y <- list(
    matrix_two_columns = matrix(c(0, 1, 0, 0, 0, 0, 0, 0), nrow = n_S),
    matrix_one_column = matrix(c(0, 1, 0, 1), nrow = n_S),
    array_three_dimensions = array(c(0, 1, 0, 1), dim = c(2L, 2L, 1L)),
    array_one_dimension = array(c(0, 1, 0, 1), dim = n_S),
    short_vector = c(0, 1), long_vector = c(0, 1, 0, 1, 0), empty_vector = numeric(),
    list_column = list(0, 1, 0, 1), factor_column = factor(c(0, 1, 0, 1)),
    logical_vector = c(FALSE, TRUE, FALSE, TRUE),
    character_vector = c("0", "1", "0", "1"),
    complex_vector = c(0+0i, 1+0i, 0+0i, 1+0i),
    missing_value = c(0, NA_real_, 0, 1), nan_value = c(0, NaN, 0, 1),
    infinite_value = c(0, Inf, 0, 1), negative_infinite_value = c(0, -Inf, 0, 1),
    nonbinary_fraction = c(0, .5, 0, 1), nonbinary_integer = c(0, 2L, 0, 1),
    negative_value = c(0, -1L, 0, 1))
  for (name in names(bad_Y)) {
    check(rejects(.complete_trial_stage1_fixture(with_y(bad_Y[[name]]), n_S, scenario)),
      paste("malformed Y rejected:", name))
  }
  check(rejects(.complete_trial_stage1_fixture(baseline, n_S, scenario)),
    "missing Y rejected")
  valid <- with_y(c(0L, 1L, 0L, 1L))
  check(rejects(.complete_trial_stage1_fixture(valid[-1L, , drop = FALSE], n_S, scenario)),
    "existing exact baseline-row-count check retained")
  check(identical(had_seed, exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) &&
    identical(previous_seed, if (had_seed) get(".Random.seed", envir = .GlobalEnv) else NULL) &&
    identical(previous_kind, RNGkind()), "checks create or consume no RNG state")
  cat("Stage1-fixture-shape checks passed:", checks, "\n")
  invisible(checks)
}

if (sys.nframe() == 0L) run_stage1_fixture_shape_tests()
