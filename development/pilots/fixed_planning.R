# Paired summaries and an optional, local planning interface. See FIXED_HISTORY.md.
# Source R/load_aim1.R, lock_timing.R, lock_timing_summary.R and fixed_history.R first.
fh_derive <- function(x, M, limit = c(1L, 1L)) {
  stopifnot(is.numeric(limit), length(limit) == 2L, all(is.finite(limit)),
            all(limit == floor(limit)), all(limit >= 1L), all(limit <= 1e5))
  # limit = c(a,b) means remaining CC:E <= a:b. Compute with integer counts.
  capacity <- floor(as.double(limit[1]) * x$remaining_E / limit[2])
  initial <- x$planned_CC - x$CC_at_lock
  x$headroom <- pmax(capacity - initial, 0)
  x$excess <- pmax(x$remaining_CC - capacity, 0)
  x$prior_excess <- pmax(initial - capacity, 0)
  x$additional_excess <- x$excess - x$prior_excess
  x$over_limit <- ifelse(x$remaining_total > 0, as.integer(x$excess > 0), NA_integer_)
  x$new_breach <- ifelse(x$remaining_total > 0,
    as.integer(x$excess > 0 & x$prior_excess == 0), NA_integer_)
  x$either_flag <- as.integer(x$P_I_below_M == 1 | x$excess > 0)
  x$change_in_shortfall_risk <- x$P_I_below_M - x$planonly_P_I_below_M
  x$change_in_mean_gap <- x$mean_shortfall - x$planonly_mean_shortfall
  x$change_in_severe_risk <- x$P_I_below_90pct_M - x$planonly_P_I_below_90pct_M
  x$shortfall_avoided <- as.integer(x$change_in_shortfall_risk == -1)
  x$shortfall_introduced <- as.integer(x$change_in_shortfall_risk == 1)
  x$saved_CC <- M - x$final_CC
  stopifnot(all(x$additional_excess >= 0), all(x$additional_excess <= x$topup_size))
  x
}

# Single fixed database and conditioning context only. No pooling of panels.
fh_summary <- function(x, n, M, kappas, shifts, limit = c(1L,1L)) {
  prototype_count(n, "n", 2L)
  stopifnot(nrow(x) == n * length(kappas) * length(shifts),
    all(x$kappa %in% kappas), all(x$shift_SD %in% shifts),
    !anyDuplicated(kappas), !anyDuplicated(shifts),
    length(unique(x$pool)) <= 1L, length(unique(x$context)) <= 1L,
    all(x$replicate_id %in% seq_len(n)), !anyDuplicated(x[c("replicate_id","shift_SD","kappa")]))
  if (M == 155 && setequal(kappas, c(.3,.5,.7)) && setequal(shifts,c(0,.4,1,2)))
    lt_check(x,n,M)
  m <- lt_metrics(M, x$planned_CC, x$E_at_lock, x$CC_at_lock, x$final_CC, x$final_ESS)
  for (nm in names(m)) {
    if (!isTRUE(all.equal(x[[nm]], m[[nm]], tolerance = 1e-10))) stop("Bad metric: ",nm)
  }
  stopifnot(all(x$threshold_E == ceiling(x$kappa*M)),
    all(x$threshold_CC == ceiling(x$kappa*x$planned_CC)),
    all(x$E_at_lock >= x$threshold_E), all(x$CC_at_lock >= x$threshold_CC),
    all(x$E_at_lock == x$threshold_E | x$CC_at_lock == x$threshold_CC),
    all(x$planonly_I >= x$planned_CC),
    all(x$planonly_P_I_below_M == (x$planonly_I < M)),
    all(x$planonly_P_I_below_90pct_M == (x$planonly_I < .9*M)),
    all(abs(x$planonly_mean_shortfall - pmax(M-x$planonly_I,0)) < 1e-8))
  x <- fh_derive(x, M, limit)
  keys <- c(lt_keys, "headroom","excess","prior_excess","additional_excess",
            "over_limit","new_breach","either_flag","saved_CC")
  rows <- contrasts <- list()
  for (s in sort(shifts)) {
    previous <- list()
    for (k in sort(kappas)) {
      v <- x[x$shift_SD == s & x$kappa == k, ]
      v <- v[order(v$replicate_id), ]
      stopifnot(all(v$replicate_id == seq_len(n)))
      a <- lt_moments(v, keys)
      a$p90_extra_CC <- unname(quantile(v$topup_size, .9, type = 1))
      a$p90_excess <- unname(quantile(v$excess, .9, type = 1))
      a$n_short <- sum(v$P_I_below_M)
      a$n_over <- sum(v$over_limit, na.rm = TRUE)
      a$n_fallback <- sum(v$final_fit %in% c("numerical_fallback", "no_eligible_ec"))
      rows[[length(rows)+1L]] <- data.frame(shift_SD = s, kappa = k, a)
      for (earlier in previous) {
        stopifnot(identical(v$planned_CC, earlier$planned_CC),
                  identical(v$planonly_I, earlier$planonly_I))
        d <- v[keys] - earlier[keys]
        contrasts[[length(contrasts)+1L]] <- data.frame(shift_SD = s,
          early = earlier$kappa[1], late = k, lt_moments(d, keys))
      }
      previous[[length(previous)+1L]] <- v
    }
  }
  list(cells = do.call(rbind, rows), contrasts = do.call(rbind, contrasts))
}

# Local research interface. The user supplies only synthetic or approved
# baseline-only frames. Never return patient rows or write to disk.
fh_plan <- function(history, stage1 = NULL, draw = NULL, cfg = lt_config(),
                    n = 50L, seed = 87192743L, forecast_seed = 601286951L,
                    kappas = c(.3,.5,.7), shifts = c(0,.4,1,2), unit = .25,
                    limit = c(1L,1L), engine = c("reference","cached"),
                    reserved = character()) {
  prototype_count(n,"n",2L)
  prototype_count(seed,"seed",1L)
  prototype_count(forecast_seed,"forecast_seed",1L)
  engine <- match.arg(engine)
  if (seed == forecast_seed || seed == 746128903L || seed == 65281937L ||
      forecast_seed == 65281937L || forecast_seed == 746128903L)
    stop("Use distinct seeds not shared with earlier pilots.")
  if (is.null(draw)) stop("Supply a baseline generator draw(n, stage); see FIXED_HISTORY.md.")
  if (!is.numeric(kappas) || length(kappas) < 2L || anyDuplicated(kappas) ||
      !all(is.finite(kappas)) || any(kappas <= 0 | kappas >= 1) ||
      !is.numeric(shifts) || !length(shifts) || anyDuplicated(shifts) ||
      !all(is.finite(shifts)) || length(unit) != 1L || !is.numeric(unit) ||
      !is.finite(unit) || unit <= 0 || !is.numeric(limit) || length(limit) != 2L ||
      !all(is.finite(limit)) || any(limit != floor(limit)) || any(limit < 1 | limit > 1e5))
    stop("Check timing grid, shift scale, and positive integer CC:E limit.")
  jobs <- lt_streams(n, seed)
  state <- function(s) paste(s, collapse = ":")
  starts <- unlist(lapply(jobs, function(j) vapply(j, state, character(1))), use.names = FALSE)
  if (!is.null(stage1)) starts <- c(starts, state(make_prototype_streams(forecast_seed)$planning_prediction))
  if (anyDuplicated(starts) || any(starts %in% reserved)) stop("RNG starting state already reserved.")
  prep <- fh_prepare(history, stage1, cfg, engine, forecast_seed, draw)
  rows <- lapply(seq_len(n), function(i) fh_one(prep,i,jobs[[i]],shifts,kappas,unit,
                                                fast = engine == "cached"))
  x <- do.call(rbind, rows)
  ans <- fh_summary(x,n,cfg$M,kappas,shifts,limit)
  ans$settings <- list(history_rows = nrow(history), stage1_fixed = !is.null(stage1),
    n = n, M = cfg$M, n_S = cfg$n_S, B = cfg$B, xi = cfg$xi, rho_min = cfg$rho_min,
    unit = unit, limit_CC_to_E = limit, seed = seed, engine = engine,
    forecast_seed = if (is.null(stage1)) NA_integer_ else forecast_seed)
  ans
}

# Descriptive screen of a *single* pool and conditioning context. Require the
# complete grid and an active remainder on all paths; otherwise review manually.
# Bounds describe Monte Carlo uncertainty conditional on the input, not a trial.
fh_screen <- function(cells, short_limit, allocation_limit, alpha = .05) {
  prob <- function(z) is.numeric(z) && length(z)==1L && is.finite(z) && z>0 && z<1
  fields <- c("kappa","shift_SD","replicates","n_with_remaining","n_short","n_over")
  stopifnot(prob(short_limit), prob(allocation_limit), prob(alpha), is.data.frame(cells),
    nrow(cells)>0L, all(fields %in% names(cells)), length(unique(cells$pool))<=1L,
    length(unique(cells$context))<=1L, all(vapply(cells[fields],is.numeric,logical(1))),
    all(is.finite(as.matrix(cells[fields]))), all(cells$kappa>0 & cells$kappa<1),
    !anyDuplicated(cells[c("kappa","shift_SD")]),
    nrow(cells)==length(unique(cells$shift_SD))*length(unique(cells$kappa)))
  n <- unique(cells$replicates)
  counts <- as.matrix(cells[c("n_short","n_over")])
  stopifnot(length(n)==1L,n>=2,n==floor(n),all(cells$n_with_remaining==n),
    all(counts>=0 & counts<=n & counts==floor(counts)))
  # One-sided exact binomial upper bounds, Bonferroni within the supplied panel.
  # Do not infer joint coverage across alternative, post-selected panels.
  upper <- function(count) {
    v <- rep(1,length(count))
    ii <- count<n
    v[ii] <- qbeta(alpha/(2*nrow(cells)),count[ii]+1,n-count[ii],lower.tail=FALSE)
    v
  }
  s <- cells[fields]
  s$upper_short <- upper(s$n_short)
  s$upper_allocation <- upper(s$n_over)
  s$within_limits <- s$upper_short<=short_limit & s$upper_allocation<=allocation_limit
  screen <- do.call(rbind,lapply(sort(unique(s$kappa)),function(k) {
    u <- s[s$kappa==k,]
    data.frame(kappa=k, worst_short=max(u$upper_short),
      worst_allocation=max(u$upper_allocation), all_scenarios_within=all(u$within_limits))
  }))
  list(by_shift=s, by_timing=screen, limits=c(short=short_limit,allocation=allocation_limit),
       alpha=alpha, family_size=2*nrow(s))
}
