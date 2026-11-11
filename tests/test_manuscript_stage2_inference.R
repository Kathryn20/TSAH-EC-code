# Analytic Section 6.3 checks. Uses handwritten outcomes and a private fixed-SE
# bootstrap double: no patients, Source PS fits, bootstrap draws or RNG allocation.
run_manuscript_stage2_inference_tests <- function() {
  source("R/load_design.R", local = FALSE)
  had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  seed_before <- if (had_seed) get(".Random.seed", envir = .GlobalEnv) else NULL
  kind_before <- RNGkind()
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Manuscript inference check failed: ", label)
  }
  trial <- data.frame(id = paste0("handwritten-", 1:12),
    X1 = 0, X2 = 0, X3 = 0, X4 = -5, X5 = 0, X6 = 0,
    arm = c(rep("E", 8), rep("CC", 4)),
    Y = c(rep(1, 5), rep(0, 3), 1, 1, 0, 0))
  external <- trial[FALSE, setdiff(names(trial), "arm"), drop = FALSE]
  config <- list(M = 8L, n_cc_cap = 8L, rho_min = .10, alpha_star = .05,
    B_boot = 2L, covariates = paste0("X", 1:6))
  calls <- 0L
  engine <- new.env(parent = environment(analyze_stage2))
  engine$bootstrap_prototype_ate <- function(trial, external, config, stream,
                                             branch, audit, faults) {
    stopifnot(identical(branch, "cc_only"), nrow(external) == 0L)
    calls <<- calls + 1L
    list(draws = prototype_empty_bootstrap(), indices = list(), se = .07,
         successful = TRUE, failure_reason = NULL)
  }
  analyze <- analyze_stage2
  environment(analyze) <- engine
  streams <- list(bootstrap_hybrid = "unused-unit-test", bootstrap_cc = "unused-unit-test")
  for (alpha in c(.05, .10)) {
    config$alpha_star <- alpha
    result <- analyze(trial, external, config, streams, ec_eligible = FALSE)
    expected <- .125 + c(-1, 1) * stats::qnorm(.975) * .07
    check(identical(result$estimate, .125) && identical(result$se, .07),
          "the handwritten point estimate and fixed SE are retained")
    check(isTRUE(all.equal(c(result$ci_lower, result$ci_upper), expected,
                           tolerance = 1e-14)),
          "the primary interval uses z_0.975 at both decision thresholds")
    check(identical(result$ci_level, .95),
          "reported confidence level is 95 percent")
    check(result$ci_lower < 0 && result$ci_upper > 0 &&
            identical(result$phi2, 1L) &&
            identical(result$phi2, as.integer(result$z > stats::qnorm(1 - alpha))) &&
            abs(result$p_one_sided - stats::pnorm(.125/.07, lower.tail = FALSE)) < 1e-14,
          "the one-sided test can reject when the 95 percent interval contains zero")
    check(isTRUE(all.equal(c(result$ci90_lower, result$ci90_upper),
            .125 + c(-1, 1) * stats::qnorm(.95) * .07, tolerance = 1e-14)),
          "supporting 90 percent intervals retain their endpoints")
  }
  check(.125 - stats::qnorm(.95) * .07 > 0 && .125 - stats::qnorm(.975) * .07 < 0,
        "the fixture distinguishes the supporting 90 percent and primary 95 percent intervals")
  check(calls == 2L && identical(RNGkind(), kind_before) &&
          identical(exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE), had_seed) &&
          (!had_seed || identical(get(".Random.seed", envir = .GlobalEnv), seed_before)),
        "private arithmetic checks consume no random numbers")
  cat("PASS: manuscript Stage 2 inference checks:", checks,
      "; zero patients, Source PS fits, bootstrap draws or trial executions.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) run_manuscript_stage2_inference_tests()
