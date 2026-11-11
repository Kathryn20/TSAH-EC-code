# Complete Cartesian-grid contract only. Tiny exact planning; no trial or RNG draw.
run_calibration_grid_coverage_tests <- function() {
  source("R/load_calibration.R", local = FALSE)
  checks <- 0L
  check <- function(ok, label) {
    checks <<- checks + 1L
    if (!isTRUE(ok)) stop("Calibration grid coverage check failed: ", label,
                          call. = FALSE)
  }
  rejects <- function(object, pattern, label) {
    object$preparation_signature <- .target_rule_md5(
      object[setdiff(names(object), "preparation_signature")])
    error <- tryCatch({ validate_calibration_preparation(object); NULL }, error = identity)
    check(inherits(error, "error") && grepl(pattern, conditionMessage(error), fixed = TRUE), label)
  }
  had_rng <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  previous_rng <- if (had_rng) get(".Random.seed", envir = .GlobalEnv) else NULL
  on.exit({
    if (had_rng) assign(".Random.seed", previous_rng, envir = .GlobalEnv)
    else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
      rm(".Random.seed", envir = .GlobalEnv)
    }
  }, add = TRUE)
  set.seed(710061L)
  rng <- .Random.seed
  config <- list(n_S = 4L, r_L = 1L, r_U = 3L,
    experimental_prior = c(1, 1), control_prior = c(4.5, 5.5),
    theta_L = .10, eta_grid = c(.90, 1), theta_U_grid = c(.999, 1),
    candidates = 1L, p0 = .45, p1 = .60, alpha_star = .05,
    manuscript_commit = "3d0b1ae7003dbf4a1f31d1f49696b991903c23bb",
    grid_scope = "debug_subgrid")
  preparation <- prepare_calibration_candidates(config)
  check(isTRUE(validate_calibration_preparation(preparation)),
        "the constructor's complete canonical grid remains valid")
  check(preparation$threshold_pair_count == 4L &&
          identical(preparation$aliases$pair_id, sprintf("pair-%03d", 1:4)) &&
          length(preparation$candidates) == 1L &&
          all(preparation$candidates[[1L]]$target_rule$mapping$M == 0L),
        "the tiny fixture retains all four aliases and its zero mapping")
  refresh_aliases <- function(object) {
    for (id in names(object$candidates)) {
      aliases <- object$aliases[object$aliases$candidate_id == id, , drop = FALSE]
      rownames(aliases) <- NULL
      object$candidates[[id]]$aliases <- aliases
    }
    object
  }

  # Same number of rows and same M vectors: count-only validation misses this.
  changed <- preparation
  changed$aliases[4L, c("eta", "theta_U")] <- changed$aliases[2L, c("eta", "theta_U")]
  changed$pair_mappings[[4L]] <- changed$pair_mappings[[2L]]
  rejects(refresh_aliases(changed), "every declared threshold pair exactly once",
          "a resealed duplicate pair cannot replace an omitted pair")

  changed <- preparation
  changed$pair_mappings[[4L]] <- changed$pair_mappings[[2L]]
  rejects(changed, "pair trace does not match",
          "a trace cannot be relabelled with a different eta despite identical M")
  changed <- preparation
  changed$pair_mappings[[4L]] <- changed$pair_mappings[[3L]]
  rejects(changed, "pair trace does not match",
          "a trace cannot be relabelled with a different theta_U despite identical M")

  changed <- preparation
  changed$aliases <- changed$aliases[-4L, , drop = FALSE]
  changed$pair_mappings <- changed$pair_mappings[-4L]
  changed$threshold_pair_count <- 3L
  changed$candidate_table$alias_count <- 3L
  rejects(refresh_aliases(changed), "every declared threshold pair exactly once",
          "a reduced pair count cannot redefine the declared Cartesian grid")

  changed <- preparation
  changed$aliases <- changed$aliases[c(1L, 3L, 2L, 4L), , drop = FALSE]
  rownames(changed$aliases) <- NULL
  changed$pair_mappings <- changed$pair_mappings[changed$aliases$pair_id]
  rejects(refresh_aliases(changed), "every declared threshold pair exactly once",
          "pair order remains the constructor's canonical lexicographic order")
  changed <- preparation
  changed$aliases$theta_U[4L] <- .95
  rejects(refresh_aliases(changed), "every declared threshold pair exactly once",
          "an undeclared threshold cannot enter a resealed preparation")
  changed <- preparation
  changed$aliases$pair_id[4L] <- changed$aliases$pair_id[3L]
  rejects(changed, "every declared threshold pair exactly once",
          "duplicate pair IDs are rejected")
  changed <- preparation
  changed$aliases$candidate_id[4L] <- "unknown-candidate"
  rejects(changed, "every declared threshold pair exactly once",
          "each alias must refer to an actual unique candidate")
  changed <- preparation
  changed$aliases$eta[4L] <- NA_real_
  rejects(changed, "every declared threshold pair exactly once",
          "missing pair values are rejected before trace lookup")
  check(identical(.Random.seed, rng),
        "planning and all resealed-artifact checks consume no caller RNG")
  cat("PASS: calibration Cartesian-grid checks:", checks,
      "; tiny exact planning only; zero random trials.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) run_calibration_grid_coverage_tests()
