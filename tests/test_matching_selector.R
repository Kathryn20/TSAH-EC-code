# Deterministic checks for the matching selector. No trials or RNG draws.
source("R/load_design.R")
source("development/debug/matching_selector.R")

local({
  checks <- 0L
  check <- function(ok, label) {
    if (!isTRUE(ok)) stop("Matching selector check failed: ", label, call. = FALSE)
    checks <<- checks + 1L
  }

  reference <- c(0, 0, .25, 1, 3)
  historical <- c(1.25, .25, -.25, .7)
  ids <- c("Z", "C", "A", "B")
  matched <- .matching_ec_indices(reference, historical, ids, .25)
  check(identical(matched$matches$reference_index, seq_along(reference)) &&
        identical(matched$matches$reference_score, reference),
        "one audit row per reference in original order")
  check(identical(matched$matches$historical_id, c("A", "A", "C", "Z", NA_character_)),
        "one nearest neighbor per reference, with replacement")
  check(identical(matched$index, 1:3), "unique matched rows in original historical order")
  check(identical(matched$matches$distance, c(.25, .25, 0, .25, NA_real_)),
        "radius equality is accepted and unmatched distance is missing")
  check(historical[match("A", ids)] < min(reference) &&
        matched$matches$historical_id[[1L]] == "A",
        "historical scores outside the reference range can match")
  permute <- c(3L, 4L, 1L, 2L)
  shuffled <- .matching_ec_indices(reference, historical[permute], ids[permute], .25)
  check(identical(shuffled$matches, matched$matches) &&
        identical(shuffled$index, c(1L, 3L, 4L)),
        "tied scores use historical ID order rather than row order")
  exact <- .matching_ec_indices(c(.25, .5), historical, ids, 0)
  check(identical(exact$matches$historical_id, c("C", NA_character_)) &&
        identical(exact$index, 2L), "zero radius permits exact matches")
  empty_history <- .matching_ec_indices(reference, numeric(), character(), .25)
  check(identical(empty_history$index, integer()) && nrow(empty_history$matches) == length(reference) &&
        all(is.na(empty_history$matches$historical_id)) && all(is.na(empty_history$matches$distance)),
        "empty history yields explicit unmatched rows")
  empty_pool <- .matching_ec_indices(c(2, 3), historical, ids, .25)
  check(identical(empty_pool$index, integer()) && all(is.na(empty_pool$matches$historical_id)),
        "nonempty history with all candidates beyond the radius gives an empty pool")
  err <- tryCatch(.matching_ec_indices(c(NA_real_, 3), historical, ids, .25, "planning"),
                  error = identity)
  check(inherits(err, "tsah_numerical_failure") && identical(err$stage, "planning"),
        "unavailable prediction raises a structured numerical failure")
  err <- tryCatch(.matching_ec_indices(reference, historical, ids, Inf), error = identity)
  check(inherits(err, "tsah_numerical_failure"), "unavailable radius raises a numerical failure")
  err <- tryCatch(.matching_ec_indices(reference, historical, rep("duplicate", 4), .25),
                  error = identity)
  check(inherits(err, "error") && !inherits(err, "tsah_numerical_failure"),
        "invalid IDs are data errors")

  cfg <- list(B = 3L, xi = .5, quantile_type = 7L)
  draws <- data.frame(ess = c(0, 0, 10), available = rep(TRUE, 3L))
  check(prototype_summarize_ess(draws, cfg) == 0,
        "an available empty pool with ESS zero contributes to the planning median")
  draws$ess[2L] <- NA_real_
  draws$available[2L] <- FALSE
  err <- tryCatch(prototype_summarize_ess(draws, cfg), error = identity)
  check(inherits(err, "tsah_numerical_failure"),
        "an unavailable ESS is neither zero nor excluded from the planning median")
  cat("Matching selector checks passed:", checks, "deterministic checks.\n")
})
