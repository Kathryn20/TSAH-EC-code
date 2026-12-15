# Fixed additional X5-shift study. Loading this file allocates no random streams.
aim1_shift_output_dir <- function() {
  path.expand(Sys.getenv("TSAHEC_AIM1_SHIFT_OUTPUT",
    "/example/rcc/tsahec_runs/aim1_x5_shift_run01"))
}

aim1_shift_inputs <- function() {
  keys <- c("x5_shift_025", "x5_shift_050")
  seeds <- setNames(c(2026112591L, 2026112592L), keys)
  supplied <- Sys.getenv("TSAHEC_AIM1_SHIFT_SEEDS")
  if (nzchar(supplied)) {
    values <- trimws(strsplit(supplied, ",", fixed = TRUE)[[1L]])
    if (length(values) != 2L || any(!grepl("^[1-9][0-9]*$", values)) ||
        any(!is.finite(as.numeric(values))) ||
        any(as.numeric(values) >= .Machine$integer.max)) {
      stop("Supply exactly two positive integer seeds in 0.25, 0.50 shift order.")
    }
    seeds <- setNames(as.integer(values), keys)
  }
  prior <- character()
  path <- Sys.getenv("TSAHEC_AIM1_SHIFT_PRIOR_LIST")
  if (nzchar(path)) {
    path <- path.expand(path)
    if (!file.exists(path)) stop("The additional prior-schedule path list is missing.")
    prior <- trimws(readLines(path, warn = FALSE))
    prior <- prior[nzchar(prior)]
  }
  aim1_shift_rcc_config(
    validation_review_dir = Sys.getenv("TSAHEC_AIM1_SHIFT_VALIDATION_REVIEW",
      "/example/rcc/tsahec_runs/manuscript_grid155_b5ae76e_01/validation_R4000_review.kOzeDK"),
    primary_results_dir = Sys.getenv("TSAHEC_AIM1_SHIFT_PRIMARY_RESULTS",
      "/example/rcc/tsahec_runs/aim1_n70_x42_M155_R2000_01"),
    supplementary_results_dir = Sys.getenv("TSAHEC_AIM1_SHIFT_SUPPLEMENTARY_RESULTS",
      "/example/rcc/tsahec_runs/supplementary_run01"),
    output_dir = aim1_shift_output_dir(), seeds = seeds,
    prior_rng_schedule_files = prior)
}
