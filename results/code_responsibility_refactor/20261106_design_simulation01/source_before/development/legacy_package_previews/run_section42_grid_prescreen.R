# Section 4.2 exploratory grid comparison using the installed tsahec package.
local({
  .libPaths(c(path.expand("~/Library/R/tsahec-library"), .libPaths()))
  ns <- asNamespace("tsahec")
  n_S <- 68L
  r_U <- 45L
  x <- 29:44
  etas <- (90:99) / 100
  theta_U <- seq.int(35L, 60L, by = 5L) / 100
  theta_L <- .10
  p0 <- .45
  p1 <- .60
  alpha_star <- .05
  prior_E <- c(1, 1)
  prior_C <- c(9, 11)
  grids <- list("140-200" = 140:200, "120-200" = 120:200, "120-180" = 120:180)
  m_all <- grids[["120-200"]]

  pairs <- expand.grid(eta = etas, theta_U = theta_U)
  pairs <- pairs[order(pairs$eta, pairs$theta_U), ]
  pairs$pair_id <- sprintf("pair-%03d", seq_len(nrow(pairs)))
  stopifnot(nrow(pairs) == 60L)

  # With m fixed, the experimental posterior depends on x+s through k.
  # Share its calculation across x, eta, theta_U and all three grids.
  prep <- array(NA_real_, dim = c(length(x), length(m_all), length(etas)))
  start <- proc.time()[["elapsed"]]
  for (j in seq_along(m_all)) {
    m <- m_all[j]
    responses <- 0:m
    p_C <- ns$beta_binomial_mass(m, prior_C[1], prior_C[2])
    conditional <- vapply(seq.int(min(x), max(x) + m), function(k) {
      pop <- ns$posterior_superiority(
        prior_E[1] + k, prior_E[2] + n_S + m - k,
        prior_C[1] + responses, prior_C[2] + m - responses
      )
      vapply(etas, function(eta) sum(p_C[pop >= eta]), numeric(1))
    }, numeric(length(etas)))
    for (i in seq_along(x)) {
      p_E <- ns$beta_binomial_mass(m, prior_E[1] + x[i], prior_E[2] + n_S - x[i])
      columns <- x[i] + responses - min(x) + 1L
      prep[i, j, ] <- vapply(seq_along(etas), function(h) {
        min(1, sum(p_E * conditional[h, columns]))
      }, numeric(1))
    }
    if (m %% 10L == 0L) message("Finished shared PreP through m = ", m)
  }
  stopifnot(all(is.finite(prep)), all(prep >= 0 & prep <= 1))
  prep_seconds <- proc.time()[["elapsed"]] - start

  m_ref <- c(0L, m_all)
  q0 <- vapply(m_ref, ns$exact_reference_probability, numeric(1),
               p_e = p0, p_c = p0, alpha_star = alpha_star)
  q1 <- vapply(m_ref, ns$exact_reference_probability, numeric(1),
               p_e = p1, p_c = p0, alpha_star = alpha_star)
  b0 <- dbinom(x, n_S, p0)
  b1 <- dbinom(x, n_S, p1)
  early0 <- pbinom(r_U - 1L, n_S, p0, lower.tail = FALSE)
  early1 <- pbinom(r_U - 1L, n_S, p1, lower.tail = FALSE)

  screen_grid <- function(label, grid) {
    m_index <- match(grid, m_all)
    paths <- lapply(seq_len(nrow(pairs)), function(i) {
      probabilities <- prep[, m_index, match(pairs$eta[i], etas)]
      threshold <- pairs$theta_U[i]
      M <- apply(probabilities, 1L, function(z) {
        qualifying <- which(z >= threshold)
        if (length(qualifying)) grid[qualifying[1L]] else 0L
      })
      max_prep <- apply(probabilities, 1L, max)
      data.frame(grid = label, pair_id = pairs$pair_id[i], x = x, M = M,
                 status = ifelse(M > 0L, "selected",
                   ifelse(max_prep < theta_L, "post_continuation_futility",
                          "target_size_infeasible_within_grid")),
                 max_PreP = max_prep)
    })
    keys <- vapply(paths, function(z) paste(z$M, collapse = ","), character(1))
    first <- match(keys, keys)
    stats <- do.call(rbind, lapply(paths, function(z) {
      M <- z$M
      enters <- M > 0L
      q_index <- match(M, m_ref)
      data.frame(M_at_41 = M[x == 41L], max_M = max(M), mean_M = mean(M),
        positive_M_paths = sum(enters),
        stage2_entry_H0 = sum(b0[enters]), stage2_entry_H1 = sum(b1[enters]),
        pi_tilde_0 = early0 + sum(b0 * q0[q_index]),
        pi_tilde_1 = early1 + sum(b1 * q1[q_index]),
        reference_enrollment_H0 = n_S + 2 * sum(b0 * M),
        reference_expected_enrollment = n_S + 2 * sum(b1 * M))
    }))
    tab <- cbind(data.frame(grid = label), pairs, stats)
    tab$candidate_id <- paste(label, tab$pair_id[first], sep = "__")
    tab$representative <- !duplicated(keys)
    tab$alias_count <- tabulate(first, nbins = nrow(tab))[first]
    tab$pi1_max <- early1 + tab$stage2_entry_H1
    tab$feasible <- early0 <= .05 & tab$pi1_max >= .80
    tab$reference_pass <- tab$feasible & tab$pi_tilde_0 <= .10 & tab$pi_tilde_1 >= .80
    shortlist <- ns$rank_reference_candidates(tab[tab$representative, ], max_shortlist = 3L)
    tab$shortlist_rank <- match(tab$candidate_id, shortlist)
    list(pairs = tab, paths = do.call(rbind, paths))
  }

  screened <- Map(screen_grid, names(grids), grids)
  all_pairs <- do.call(rbind, lapply(screened, function(z) z$pairs))
  all_paths <- do.call(rbind, lapply(screened, function(z) z$paths))
  shortlist <- subset(all_pairs, representative & !is.na(shortlist_rank))
  shortlist <- shortlist[order(match(shortlist$grid, names(grids)), shortlist$shortlist_rank), ]
  grid_summary <- do.call(rbind, lapply(screened, function(z) {
    d <- subset(z$pairs, representative)
    data.frame(grid = d$grid[1L], parameter_pairs = nrow(z$pairs), unique_mappings = nrow(d),
               feasible = sum(d$feasible), reference_pass = sum(d$reference_pass),
               shortlisted = sum(!is.na(d$shortlist_rank)))
  }))

  metrics <- c("M_at_41", "positive_M_paths", "stage2_entry_H0", "stage2_entry_H1",
               "pi_tilde_0", "pi_tilde_1", "reference_enrollment_H0",
               "reference_expected_enrollment")
  compare <- function(from, to) {
    a <- screened[[from]]$pairs
    b <- screened[[to]]$pairs
    stopifnot(identical(a$pair_id, b$pair_id))
    change <- b[metrics] - a[metrics]
    names(change) <- paste0("delta_", names(change))
    cbind(data.frame(from = from, to = to), pairs,
          reference_pass_before = a$reference_pass,
          reference_pass_after = b$reference_pass, change)
  }
  changes <- rbind(compare("140-200", "120-200"), compare("120-200", "120-180"))
  stopifnot(nrow(all_pairs) == 180L, nrow(all_paths) == 180L * length(x),
            nrow(changes) == 120L)

  root <- path.expand(Sys.getenv("TSAHEC_PRESCREEN_DIR", "~/tsahec_runs/section42_prescreen"))
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  out <- tempfile("three_grids_", tmpdir = root)
  stopifnot(dir.create(out))
  outputs <- list(grid_summary = grid_summary, all_parameter_pairs = all_pairs,
                  all_mappings = all_paths, shortlist = shortlist, paired_changes = changes)
  for (name in names(outputs)) {
    write.csv(outputs[[name]], file.path(out, paste0(name, ".csv")), row.names = FALSE)
  }
  saveRDS(list(purpose = "exact_binomial_reference_prescreen", test_only = TRUE,
    formal_trial_executions = 0L, manuscript_commit = "386214537f8dac33967dbc7576053ab533f0e262",
    priors = list(E = prior_E, C = prior_C), n_S = n_S, x = x, r_U = r_U,
    alpha_star = alpha_star, p0 = p0, p1 = p1, theta_L = theta_L, pairs = pairs,
    grids = grids, m_all = m_all, etas = etas, PreP = prep, prep_seconds = prep_seconds,
    reference_q = data.frame(m = m_ref, q0 = q0, q1 = q1),
    package_version = as.character(packageVersion("tsahec")), session = sessionInfo()),
    file.path(out, "prescreen_audit.rds"))
  print(grid_summary, row.names = FALSE)
  print(shortlist[c("grid", "shortlist_rank", "eta", "theta_U", "M_at_41",
    "stage2_entry_H0", "stage2_entry_H1", "pi_tilde_0", "pi_tilde_1",
    "reference_expected_enrollment")], row.names = FALSE, digits = 5)
  cat("Shared PreP seconds:", round(prep_seconds, 2), "\nOutput directory:", out, "\n")
})
