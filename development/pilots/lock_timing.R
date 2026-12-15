# Exploratory, fixed-input, baseline-only pilot. Source after R/load_aim1.R.
# No changes to the frozen production source manifest or its RNG reservations.
lt_config <- function(seed = 746128903L, B = 1000L) {
  cfg <- prototype_config(n_S = 70L, x = 42L, M = 155L, n_H = 300L,
    lambda = .5, kappa = .5, rho_min = .1, xi = .5, B = B,
    B_boot = 1000L, seed = seed)
  cfg$r_U <- 50L
  cfg$run_type <- "exploratory_fixed_input_baseline_only"
  validate_prototype_config(cfg)
  cfg
}

lt_streams <- function(n, seed) {
  prototype_count(n, "replicates", 1L)
  components <- .aim1_conduct_components()
  state <- make_prototype_streams(seed)[[1L]]
  jobs <- vector("list", n)
  for (i in seq_len(n)) {
    z <- list()
    for (component in components) {
      z[[component]] <- state
      state <- parallel::nextRNGStream(state)
    }
    jobs[[i]] <- z
  }
  jobs
}

# Cached weights for the fixed type-7 predictive rule, sorted on the source logit.
# Test both nearest neighbours, even if the support has internal gaps.
.lt_draw <- function(reference, h, odds, radius) {
  s <- sort.int(reference, method = "quick")
  m <- length(s)
  j <- findInterval(h, s, all.inside = TRUE)
  keep <- h >= s[1L] & h <= s[m] &
    (abs(h - s[j]) <= radius | abs(h - s[j + 1L]) <= radius)
  w <- odds[keep]
  if (!length(w)) return(0)
  ix <- 1 + (length(w) - 1) * c(.01, .99)
  frac <- ix - floor(ix)
  q <- (1 - frac) * w[floor(ix)] + frac * w[ceiling(ix)]
  w[w < q[1L]] <- q[1L]
  w[w > q[2L]] <- q[2L]
  w <- w / max(w)
  sum(w)^2 / sum(w^2)
}

lt_plan <- function(d, cfg, stream, engine = c("reference", "cached")) {
  engine <- match.arg(engine)
  original <- function() plan_ec_information(d$stage1, d$historical, cfg, stream)
  if (engine == "reference" || !nrow(d$historical)) return(original())
  stopifnot(cfg$quantile_type == 7L, !identical(cfg[["weight_truncation"]], FALSE),
    cfg$M >= 2L, nrow(d$stage1) == cfg$n_S, !any(d$stage1$id %in% d$historical$id))
  tryCatch({
    fit <- fit_prototype_source(d$stage1, d$historical, cfg, "planning")
    z <- prototype_source_scores(fit, d$stage1)$logit
    history <- prototype_source_scores(fit, d$historical)
    radius <- prototype_support_radius(z, history$logit, "planning")
    o <- order(history$logit)
    h <- history$logit[o]
    odds <- history$prob[o] / (1 - history$prob[o])
    n <- length(z)
    v <- var(z)
    center <- mean(z)
    if (!is.finite(v) || v <= 0 || any(!is.finite(odds)) || any(odds <= 0))
      stop_prototype_numerical("planning", "delegate_to_reference")
    ess <- numeric(cfg$B)
    with_prototype_rng(stream, {
      for (b in seq_len(cfg$B)) {
        sigma2 <- (n - 1) * v / rchisq(1L, n - 1L)
        mu <- rnorm(1L, center, sqrt(sigma2 / n))
        ref <- rnorm(cfg$M, mu, sqrt(sigma2))
        if (any(!is.finite(ref))) stop_prototype_numerical("planning", "bad_draw")
        ess[b] <- .lt_draw(ref, h, odds, radius)
      }
    })
    draws <- data.frame(ess = ess, available = TRUE)
    credit <- prototype_summarize_ess(draws, cfg)
    list(ec_credit = credit, n_cc_plan = prototype_cc_requirement(cfg$M, cfg$rho_min, credit),
         draws = draws, status = "available", fit = fit)
  }, tsah_numerical_failure = function(e) original())
}

# Final pre-outcome proxy: refit using the entire trial and LOCKED IDs only.
# Do not re-screen or recompute recruitment. This is not bootstrap fallback.
lt_final <- function(impl, cfg) {
  if (!impl$ec_eligible || !nrow(impl$locked_ec))
    return(list(ess = 0, method = "no_eligible_ec"))
  tryCatch({
    fit <- fit_prototype_source(impl$trial, impl$locked_ec, cfg, "final")
    w <- source_odds_weights(fit, impl$locked_ec, cfg, "final")
    list(ess = w$ess, method = fit$method)
  }, tsah_numerical_failure = function(e) list(ess = 0, method = "numerical_fallback"))
}

lt_metrics <- function(M, plan, e, cc, target, ess) {
  args <- list(M, plan, e, cc, target, ess)
  stopifnot(all(vapply(args, is.numeric, logical(1))), all(is.finite(unlist(args))),
    all(lengths(args) %in% c(1L, max(lengths(args)))),
    all(vapply(args[1:5], function(x) all(x == floor(x)), logical(1))),
    all(M >= 1), all(plan >= 1 & plan <= M), all(e >= 0 & e <= M),
    all(cc >= 0 & cc <= plan), all(target >= plan & target <= M), all(ess >= 0))
  re <- M - e
  rc <- target - cc
  active <- (re + rc) > 0
  I <- target + ess
  data.frame(planned_CC = plan, E_at_lock = e, CC_at_lock = cc, final_CC = target,
    topup_rate = as.integer(target > plan), topup_size = target - plan,
    remaining_E = re, remaining_CC = rc, remaining_total = re + rc,
    post_CC_fraction = ifelse(active, rc / (re + rc), NA_real_),
    P_CC_gt_E = ifelse(active, as.integer(rc > re), NA_integer_),
    P_CC_gt_2E = ifelse(active, as.integer(rc > 2 * re), NA_integer_),
    mean_I = I, P_I_below_M = as.integer(I < M), mean_shortfall = pmax(M - I, 0),
    P_I_below_90pct_M = as.integer(I < .9 * M))
}

lt_one <- function(i, streams, cfg, engine = "reference") {
  d <- generate_prototype_data(cfg, streams)
  plan <- lt_plan(d, cfg, streams$planning_prediction, engine)
  initial <- design_initial_allocation(cfg$M, plan$n_cc_plan, streams$allocation_initial)
  method <- function(fit) if (is.null(fit)) "none" else fit$method
  ans <- list()
  for (delta in c(0, .10, .25, .50)) {
    trial <- d
    trial$trial_candidates$X5 <- d$trial_candidates$X5 + delta
    po <- aim1_implement_planning_only(trial, plan, initial, cfg)
    po_end <- lt_final(po, cfg)
    po_I <- plan$n_cc_plan + po_end$ess
    for (k in c(.30, .50, .70)) {
      cfg$kappa <- k
      impl <- implement_stage2(trial, plan, cfg, streams)
      op <- impl$operation
      a <- impl$allocation
      stopifnot(identical(a$initial, initial), op$n_e + op$n_cc == a$trigger_index,
        op$n_e >= a$threshold_e, op$n_cc >= a$threshold_cc,
        op$n_e == a$threshold_e || op$n_cc == a$threshold_cc,
        identical(op$screened_ids, impl$locked_ec$id),
        sum(a$resumed == "E") == cfg$M - op$n_e,
        sum(a$resumed == "CC") == op$n_cc_final - op$n_cc)
      end <- lt_final(impl, cfg)
      metrics <- lt_metrics(cfg$M, plan$n_cc_plan, op$n_e, op$n_cc, op$n_cc_final, end$ess)
      ans[[length(ans) + 1L]] <- data.frame(replicate_id = i, kappa = k,
        shift_SD = delta / .25, forecast_ESS = plan$ec_credit,
        operational_ESS = op$ec_credit, final_ESS = end$ess, metrics,
        planonly_I = po_I, planonly_P_I_below_M = as.integer(po_I < cfg$M),
        planonly_P_I_below_90pct_M = as.integer(po_I < .9 * cfg$M),
        planonly_mean_shortfall = max(cfg$M - po_I, 0),
        threshold_E = a$threshold_e, threshold_CC = a$threshold_cc,
        n_locked = nrow(impl$locked_ec), plan_status = plan$status,
        plan_fit = method(plan$fit), op_status = op$status, op_fit = method(op$fit),
        final_fit = end$method, planonly_status = po$lock_status,
        planonly_fit = method(po$operation$fit), planonly_final_fit = po_end$method)
    }
    cfg$kappa <- .50
  }
  do.call(rbind, ans)
}
