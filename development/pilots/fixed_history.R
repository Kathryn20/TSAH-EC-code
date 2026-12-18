# Baseline-only fixed history experiment. Source R/load_aim1.R and lock_timing.R first.
# No outcomes, patient identifiers, historical re-sampling, or live trial decisions.
fh_frame <- function(x, cfg, label, expected = NULL) {
  need <- c("id", cfg$covariates)
  if (!is.data.frame(x) || anyDuplicated(names(x)) || !setequal(names(x), need) ||
      nrow(x) < 1L || (!is.null(expected) && nrow(x) != expected))
    stop(label, ": require only id, X1,...,X6 and the specified row count.")
  z <- x[need]
  rownames(z) <- NULL
  validate_prototype_baselines(z, cfg)
  z
}

# Known posterior membership probabilities are used ONLY to rank synthetic pools.
# X1 and X4 cancel in the likelihood ratio. No latent component flags are used.
fh_index <- function(h, lambda = .5) {
  ll <- function(p, q, a, b, sd) {
    dbinom(h$X2, 1, p, log = TRUE) + dbinom(h$X3, 1, q, log = TRUE) +
      dnorm(h$X5, a, sd, log = TRUE) + dnorm(h$X6, b, sd, log = TRUE)
  }
  mean(plogis(qlogis(lambda) + ll(.5, .5, 0, 0, .25) - ll(.2, .8, 1, 2, .50)))
}

fh_catalog <- function(cfg = lt_config(), seed = 65281937L) {
  streams <- lt_streams(101L, seed)
  pool <- lapply(streams, function(s) with_prototype_rng(s$historical_baselines, {
    shifted <- rbinom(cfg$n_H, 1L, 1 - cfg$lambda) == 1L
    .prototype_draw_baselines(cfg$n_H, "H", shifted)
  }))
  score <- vapply(pool, fh_index, numeric(1), lambda = cfg$lambda)
  tab <- data.frame(index = seq_along(pool), score = score, rank = rank(score, ties.method = "first"))
  take <- match(c(11L, 51L, 91L), tab$rank)
  keys <- c("P10", "P50", "P90")
  tab$pool <- NA_character_
  tab$pool[take] <- keys
  list(historical = setNames(pool[take], keys), catalog = tab,
       stage1 = with_prototype_rng(streams[[1]]$stage1_baselines,
         .prototype_draw_baselines(cfg$n_S, "S1")), streams = streams)
}

# Bind one complete history and, optionally, a known Stage 1. No staged trial data
# are written out. The locked forecast is computed only once per supplied cohort.
fh_prepare <- function(history, stage1 = NULL, cfg = lt_config(), engine = "reference",
                       forecast_seed = 601286951L, draw = NULL) {
  validate_prototype_config(cfg)
  engine <- match.arg(engine, c("reference","cached"))
  h <- fh_frame(history, cfg, "history")
  cfg$n_H <- nrow(h)
  if (is.null(draw)) draw <- function(n, stage) .prototype_draw_baselines(n, stage)
  stopifnot(is.function(draw))
  p <- NULL
  if (!is.null(stage1)) {
    stage1 <- fh_frame(stage1, cfg, "stage1", cfg$n_S)
    if (any(stage1$id %in% h$id)) stop("History and Stage 1 IDs overlap.")
    s <- make_prototype_streams(forecast_seed)
    p <- lt_plan(list(stage1 = stage1, historical = h), cfg, s$planning_prediction, engine)
    p <- p[c("ec_credit","n_cc_plan","status")]
  }
  list(historical = h, stage1 = stage1, plan = p, cfg = cfg, engine = engine, draw = draw)
}

# The reference path is the repository implementation. For simulation only,
# certify overlap by a strictly positive vector in the null space of the signed
# design. If the certificate or fit checks fail, use the full repository path.
# No modifications to any global function or production solver settings.
.fh_fit <- function(trial, historical, config, stage, audit = NULL, faults = list()) {
  standard <- function() fit_prototype_source(trial, historical, config, stage, audit, faults)
  if (length(faults) || !is.null(audit) || !nrow(historical)) return(standard())
  covs <- config[["source_covariates"]]
  if (is.null(covs)) covs <- config$covariates
  x <- rbind(as.matrix(trial[covs]), as.matrix(historical[covs]))
  center <- colMeans(x)
  scale <- apply(x, 2L, sd)
  if (any(!is.finite(scale) | scale <= 0)) return(standard())
  design <- cbind(1, sweep(sweep(x, 2L, center, "-"), 2L, scale, "/"))
  y <- c(rep(1L, nrow(trial)), rep(0L, nrow(historical)))
  q <- qr(design)
  if (q$rank != ncol(design) || rcond(qr.R(q)) < 1e-6) return(standard())
  fit <- .prototype_capture_fit(glm.fit(design, y, family = binomial("logit"),
    control = do.call(glm.control, config$glm_control), singular.ok = FALSE))
  if (fit$failed || length(fit$warnings) || !is.null(.prototype_fit_check(fit$value, design)))
    return(standard())
  r <- qr.resid(q, y - fit$value$fitted.values)
  if (any(!is.finite(r)) || min((2 * y - 1) * r) < 1e-9 ||
      max(abs(crossprod(design, r))) > 1e-10) return(standard())
  structure(list(model = fit$value, method = "certified_mle", covariates = covs,
    center = center, scale = scale, stage = stage, n_trial = nrow(trial),
    n_historical = nrow(historical)), class = "prototype_source_fit")
}

.fh_engine <- function(fast) {
  env <- new.env(parent = environment(implement_stage2))
  for (nm in c("implement_stage2","reassess_lock_topup","aim1_implement_planning_only","lt_final")) {
    f <- get(nm, envir = environment(.fh_engine))
    environment(f) <- env
    env[[nm]] <- f
  }
  if (fast) env$fit_prototype_source <- .fh_fit
  env
}

fh_one <- function(prep, i, streams, shifts = c(0, .4, 1, 2), kappas = c(.3,.5,.7),
                   unit = .25, fast = FALSE) {
  cfg <- prep$cfg
  stopifnot(is.numeric(shifts), length(shifts) >= 1L, !anyDuplicated(shifts), all(is.finite(shifts)),
    is.numeric(kappas), length(kappas) >= 1L, !anyDuplicated(kappas), all(kappas > 0 & kappas < 1),
    is.numeric(unit), length(unit) == 1L, is.finite(unit), unit > 0, is.logical(fast), length(fast) == 1L)
  engine <- .fh_engine(fast)
  d <- list(historical = prep$historical, stage1 = prep$stage1)
  plan <- prep$plan
  if (is.null(plan)) {
    d$stage1 <- fh_frame(with_prototype_rng(streams$stage1_baselines, prep$draw(cfg$n_S, "S1")),
                          cfg, "stage1", cfg$n_S)
    plan <- lt_plan(d, cfg, streams$planning_prediction, prep$engine)
  }
  d$trial_candidates <- fh_frame(with_prototype_rng(streams$trial_baselines,
    prep$draw(2L * cfg$M, "T")), cfg, "stage2", 2L * cfg$M)
  if (anyDuplicated(c(d$historical$id, d$stage1$id, d$trial_candidates$id)))
    stop("Use distinct synthetic IDs in each source.")
  initial <- design_initial_allocation(cfg$M, plan$n_cc_plan, streams$allocation_initial)
  ans <- list()
  for (delta in shifts) {
    trial <- d
    trial$trial_candidates$X5 <- d$trial_candidates$X5 + unit * delta
    po <- engine$aim1_implement_planning_only(trial, plan, initial, cfg)
    pe <- engine$lt_final(po, cfg)
    pi <- plan$n_cc_plan + pe$ess
    for (k in kappas) {
      cfg$kappa <- k
      im <- engine$implement_stage2(trial, plan, cfg, streams)
      op <- im$operation
      a <- im$allocation
      f <- engine$lt_final(im, cfg)
      stopifnot(identical(initial, a$initial), identical(op$screened_ids, im$locked_ec$id),
        a$trigger_index == op$n_e + op$n_cc, op$n_e >= a$threshold_e, op$n_cc >= a$threshold_cc,
        op$n_e == a$threshold_e || op$n_cc == a$threshold_cc,
        sum(a$resumed == "CC") == op$n_cc_final - op$n_cc,
        sum(a$resumed == "E") == cfg$M - op$n_e)
      m <- lt_metrics(cfg$M, plan$n_cc_plan, op$n_e, op$n_cc, op$n_cc_final, f$ess)
      method <- function(obj) if (is.null(obj)) "none" else obj$method
      ans[[length(ans)+1L]] <- data.frame(replicate_id = i, kappa = k, shift_SD = delta,
        forecast_ESS = plan$ec_credit, operational_ESS = op$ec_credit, final_ESS = f$ess, m,
        planonly_I = pi, planonly_P_I_below_M = as.integer(pi < cfg$M),
        planonly_P_I_below_90pct_M = as.integer(pi < .9 * cfg$M),
        planonly_mean_shortfall = max(cfg$M - pi, 0),
        threshold_E = a$threshold_e, threshold_CC = a$threshold_cc,
        n_locked = nrow(im$locked_ec), plan_status = plan$status, op_status = op$status,
        op_fit = method(op$fit), final_fit = f$method, planonly_status = po$lock_status,
        planonly_fit = method(po$operation$fit), planonly_final_fit = pe$method)
    }
    cfg$kappa <- prep$cfg$kappa
  }
  do.call(rbind, ans)
}
