# One configuration for the 120 supplementary batches. Loading allocates no RNG.
supplementary_output_dir <- function() {
  path.expand(Sys.getenv("TSAHEC_SUPPLEMENTARY_OUTPUT",
    "/example/rcc/tsahec_runs/supplementary_run01"))
}

supplementary_inputs <- function() {
  keys <- c("kappa_030", "kappa_070", "rho_min_025", "no_truncation",
            "omit_x5", "historical_minus_020", "historical_plus_020")
  # Prespecified for this new deployment, not reserved until genuine prepare.
  seeds <- setNames(2026112491:2026112497, keys)
  supplied <- Sys.getenv("TSAHEC_SUPPLEMENTARY_SEEDS")
  if (nzchar(supplied)) {
    values <- trimws(strsplit(supplied, ",", fixed = TRUE)[[1L]])
    if (length(values) != length(keys) || any(!grepl("^[1-9][0-9]*$", values)) ||
        any(!is.finite(as.numeric(values))) || any(as.numeric(values) > .Machine$integer.max)) {
      stop("TSAHEC_SUPPLEMENTARY_SEEDS must contain seven positive integer seeds in the documented setting order.")
    }
    seeds <- setNames(as.integer(values), keys)
  }
  prior <- character()
  path <- Sys.getenv("TSAHEC_SUPPLEMENTARY_PRIOR_LIST")
  if (nzchar(path)) {
    path <- path.expand(path)
    if (!file.exists(path)) stop("The additional prior-schedule path list is missing.")
    prior <- trimws(readLines(path, warn = FALSE))
    prior <- prior[nzchar(prior)]
  }
  supplementary_rcc_config(
    validation_review_dir = Sys.getenv("TSAHEC_SUPPLEMENTARY_VALIDATION_REVIEW",
      "/example/rcc/tsahec_runs/manuscript_grid155_b5ae76e_01/validation_R4000_review.kOzeDK"),
    primary_results_dir = Sys.getenv("TSAHEC_SUPPLEMENTARY_PRIMARY_RESULTS",
      "/example/rcc/tsahec_runs/aim1_n70_x42_M155_R2000_01"),
    output_dir = supplementary_output_dir(), seeds = seeds,
    prior_rng_schedule_files = prior)
}
