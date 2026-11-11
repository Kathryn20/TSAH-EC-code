# Historical exploratory floor scan, retained for Aim 1 reference-preview compatibility.
# Its versioned values are not the current fixed-grid Calibration defaults.
# From the project root: Rscript --vanilla user/aim2_reference.R NEW_OUTPUT_DIR
# Sourcing defines the functions. This deterministic reference check has no trial runner.

aim2_reference_config <- function() {
  list(manuscript_commit = "3516203cb06fedae4777dd79ee3a315504ac7e10",
    n_S = 70L, r_L = 20L, r_U = 50L, p0 = .45, p1 = .60,
    experimental_prior = c(1, 1), control_prior = c(4.5, 5.5),
    M_range = 100:200, floor_grid = 100:200, eta_grid = (90:99) / 100,
    theta_U_grid = c(.50, .80), theta_L = .10, alpha_star = .05,
    c0 = .05, c1 = .80, n_H = 300L, x_report = 42L, M_report_reference = 155L,
    mode = "reference_only",
    calibration_status = "not_performed", validation_status = "not_performed")
}

run_aim2_reference <- function(output_dir) {
  if (!is.character(output_dir) || length(output_dir) != 1L ||
      is.na(output_dir) || !nzchar(output_dir)) stop("Supply one new output directory.")
  output_dir <- path.expand(output_dir)
  if (file.exists(output_dir)) stop("Use a new output directory: ", output_dir)

  helpers <- new.env(parent = baseenv())
  for (path in c("R/design/planning_helpers.R", "R/design/design_target_size.R",
                 "R/calibration/calibration_contract.R")) {
    if (!file.exists(path)) stop("Run from the TSAH-EC project root. Missing: ", path)
    sys.source(path, envir = helpers)
  }
  cfg <- aim2_reference_config()
  x <- seq.int(cfg$r_L + 1L, cfg$r_U - 1L)
  sizes <- cfg$M_range
  etas <- cfg$eta_grid
  floors <- cfg$floor_grid
  mass <- helpers$beta_binomial_mass
  a_C <- cfg$control_prior[1L]
  b_C <- cfg$control_prior[2L]

  # With a Beta(1,1) experimental prior, the posterior E rate is the
  # (t+1)-th order statistic of n_S+m+1 uniforms when t is total E responses.
  # Mixing the binomial order-statistic CDF over the C posterior gives PoP.
  stopifnot(identical(cfg$experimental_prior, c(1, 1)))
  prep <- array(NA_real_, c(length(x), length(sizes), length(etas)))
  for (j in seq_along(sizes)) {
    m <- sizes[j]
    s <- 0:m
    totals <- min(x):(max(x) + m)
    pop <- vapply(s, function(t_C) {
      cumsum(mass(cfg$n_S + m + 1L, a_C + t_C, b_C + m - t_C))[totals + 1L]
    }, numeric(length(totals)))
    control <- mass(m, a_C, b_C)
    success <- vapply(etas, function(eta) drop((pop >= eta) %*% control),
                      numeric(length(totals)))
    for (i in seq_along(x)) {
      experimental <- mass(m, 1L + x[i], 1L + cfg$n_S - x[i])
      prep[i, j, ] <- pmin(1, colSums(experimental * success[
        match(x[i] + s, totals), , drop = FALSE]))
    }
  }
  stopifnot(all(is.finite(prep)), all(prep >= 0 & prep <= 1))

  ms <- c(0L, sizes)
  q <- data.frame(m = ms,
    q0 = vapply(ms, helpers$exact_reference_probability, numeric(1),
      p_e = cfg$p0, p_c = cfg$p0, alpha_star = cfg$alpha_star),
    q1 = vapply(ms, helpers$exact_reference_probability, numeric(1),
      p_e = cfg$p1, p_c = cfg$p0, alpha_star = cfg$alpha_star))
  w0 <- stats::dbinom(x, cfg$n_S, cfg$p0)
  w1 <- stats::dbinom(x, cfg$n_S, cfg$p1)
  early0 <- stats::pbinom(cfg$r_U - 1L, cfg$n_S, cfg$p0, lower.tail = FALSE)
  early1 <- stats::pbinom(cfg$r_U - 1L, cfg$n_S, cfg$p1, lower.tail = FALSE)
  pairs <- expand.grid(eta = etas, theta_U = cfg$theta_U_grid, KEEP.OUT.ATTRS = FALSE)

  results <- lapply(seq_len(nrow(pairs)), function(k) {
    eta <- pairs$eta[k]
    theta_U <- pairs$theta_U[k]
    pp <- prep[, , match(eta, etas)]
    eligible <- lapply(seq_along(x), function(i) sizes[pp[i, ] >= theta_U])
    maps <- vapply(floors, function(L) {
      vapply(eligible, function(m) {
        hits <- m[m >= L]
        if (length(hits)) hits[1L] else 0L
      }, integer(1))
    }, integer(length(x)))
    index <- match(maps, ms)
    pi0 <- early0 + drop(crossprod(w0, matrix(q$q0[index], nrow = length(x))))
    pi1 <- early1 + drop(crossprod(w1, matrix(q$q1[index], nrow = length(x))))
    total <- cfg$n_S + 2 * drop(crossprod(w1, maps))
    stage2 <- drop(crossprod(w1, maps > 0L))
    ceiling <- early1 + sum(w1 * vapply(eligible, function(m) {
      if (length(m)) max(q$q1[match(m, ms)]) else 0
    }, numeric(1)))
    stopifnot(all(pi1 <= ceiling + 1e-12))
    pass <- pi0 <= cfg$c0 & pi1 >= cfg$c1
    first <- match(TRUE, pass)
    best <- if (any(pi0 <= cfg$c0)) which.max(replace(pi1, pi0 > cfg$c0, -Inf)) else NA_integer_
    scan <- data.frame(eta = eta, theta_U = theta_U, L = floors,
      M42 = maps[match(cfg$x_report, x), ], pi0_ref = pi0, pi1_ref = pi1,
      stage2_H1 = stage2, expected_ref_N_H1 = total, pass_ref_05_80 = pass)
    map_rows <- function(j) {
      M <- maps[, j]
      selected <- which(M > 0L)
      prep_at_M <- rep(NA_real_, length(x))
      prep_at_M[selected] <- pp[cbind(selected, match(M[selected], sizes))]
      max_prep <- apply(pp[, sizes >= floors[j], drop = FALSE], 1L, max)
      status <- ifelse(M > 0L, "selected", ifelse(max_prep < cfg$theta_L,
        "post_continuation_futility", "target_size_infeasible_within_grid"))
      data.frame(eta = eta, theta_U = theta_U, L = floors[j], x = x, M = M,
                 PreP_at_M = prep_at_M, status = status, max_PreP = max_prep)
    }
    list(scan = scan, base_map = map_rows(1L),
      first_map = if (is.na(first)) map_rows(1L)[FALSE, ] else map_rows(first),
      summary = data.frame(eta = eta, theta_U = theta_U,
        M42_L100 = scan$M42[1L], pi0_L100 = pi0[1L], pi1_L100 = pi1[1L],
        first_L = floors[first], M42_first = scan$M42[first], pi0_first = pi0[first],
        pi1_first = pi1[first], N_H1_first = total[first], best_L = floors[best],
        pi0_best = pi0[best], pi1_best = pi1[best], N_H1_best = total[best],
        H1_reference_ceiling = ceiling))
  })

  combine <- function(name) do.call(rbind, lapply(results, `[[`, name))
  scan <- combine("scan")
  summary <- combine("summary")
  first_maps <- combine("first_map")
  # Keep all ties at the earliest passing floor within each theta_U.
  earliest <- do.call(rbind, lapply(cfg$theta_U_grid, function(theta_U) {
    rows <- first_maps[first_maps$theta_U == theta_U, ]
    if (nrow(rows)) rows[rows$L == min(rows$L), ] else rows
  }))
  bank <- expand.grid(x = x, m = sizes, eta = etas, KEEP.OUT.ATTRS = FALSE)
  bank$PreP <- as.vector(prep)
  configuration <- data.frame(
    parameter = c(names(cfg), "hybrid_calibration_trials", "independent_validation_trials"),
    value = c(vapply(cfg, function(value) paste(value, collapse = ","), character(1)), "0", "0"))
  tables <- list(configuration = configuration, prep_bank = bank, reference_q = q,
    mappings_L100_U200 = combine("base_map"), floor_scan = scan,
    first_pass_by_pair = summary, first_pass_maps_by_pair = first_maps,
    earliest_mappings = earliest)
  if (!dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)) {
    stop("Cannot create new output directory: ", output_dir)
  }
  for (name in names(tables)) {
    utils::write.csv(tables[[name]], file.path(output_dir, paste0(name, ".csv")),
                     row.names = FALSE, na = "")
  }
  lines <- c("Reference only. Hybrid calibration trials: 0. Independent validation trials: 0.",
    paste("Manuscript commit:", cfg$manuscript_commit),
    "n_H=300 is recorded for future hybrid evaluation only.",
    sprintf("Fixed M=100:200: %d of %d pairs meet the reference criteria.",
      sum(scan$L == min(floors) & scan$pass_ref_05_80), nrow(pairs)),
    "The floor scan is a separate sensitivity check. No formal shortlist or rule was selected.",
    capture.output(print(summary, row.names = FALSE)))
  writeLines(lines, file.path(output_dir, "summary.txt"))
  cat(paste(lines[1:5], collapse = "\n"), "\nOutput directory: ", output_dir, "\n", sep = "")
  invisible(tables)
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) != 1L) stop("Use: Rscript --vanilla user/aim2_reference.R NEW_OUTPUT_DIR")
  run_aim2_reference(args[[1L]])
}
