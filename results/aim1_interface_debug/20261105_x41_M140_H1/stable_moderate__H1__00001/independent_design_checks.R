# Read-only independent arithmetic checks of the completed, saved four-method
# debug replicate. No TSAH-EC execution/fitting/generation/bootstrap is called.
args <- commandArgs(trailingOnly = TRUE)
root <- if (length(args)) args[[1L]] else dirname(normalizePath(sys.frame(1)$ofile))
status <- jsonlite::read_json(file.path(root, "run_status.json"), simplifyVector = TRUE)
stopifnot(identical(status$status, "completed"))
input_files <- list.files(root, recursive = TRUE, full.names = TRUE)
input_files <- input_files[!grepl("independent_design_", basename(input_files))]
input_hash <- tools::md5sum(input_files)
packet <- readRDS(file.path(root, "shared_packet.rds"))
records <- read.csv(file.path(root, "method_records.csv"), stringsAsFactors = FALSE)
methods <- c("support", "matching", "planning_only", "rct_only")
results <- setNames(lapply(methods, function(m) readRDS(file.path(root, "methods", m, "result.rds"))), methods)
cfg <- packet$config
checks <- data.frame(check = character(), passed = logical(), details = character())
check <- function(name, value, details = "") {
  checks[nrow(checks) + 1L, ] <<- list(name, isTRUE(value), details)
}
near <- function(a, b) isTRUE(all.equal(unname(a), unname(b), tolerance = 1e-10, check.attributes = FALSE))
score <- function(fit, data) {
  values <- as.matrix(data[fit$covariates])
  drop(cbind(1, sweep(sweep(values, 2L, fit$center, "-"), 2L, fit$scale, "/")) %*%
    fit$model$coefficients)
}
weight_info <- function(logit) {
  if (!length(logit)) return(list(weights = numeric(), ess = 0))
  raw <- plogis(logit) / (1 - plogis(logit))
  bounds <- quantile(raw, c(.01, .99), type = 7L, names = FALSE)
  w <- pmin(bounds[2L], pmax(bounds[1L], raw))
  scaled <- w / max(w)
  list(weights = w, ess = sum(scaled)^2 / sum(scaled^2))
}
nearest <- function(reference, historical, ids, radius) {
  chosen <- vapply(reference, function(z) {
    distance <- abs(z - historical)
    eligible <- which(distance <= radius)
    if (!length(eligible)) return(NA_character_)
    best <- eligible[distance[eligible] == min(distance[eligible])]
    sort(ids[best], method = "radix")[1L]
  }, character(1))
  list(matches = unname(chosen), ids = ids[ids %in% chosen])
}
bank <- packet$support_plan$planning_bank
check("one shared packet and four debug method executions", status$independent_baseline_packets == 1L &&
  status$method_stage2_executions == 4L && all(records$test_only) &&
  all(records$calibration_status == "not_calibrated"))
check("68 unconditional Stage1 baseline rows; no Y", nrow(packet$data$stage1) == 68L &&
  !"Y" %in% names(packet$data$stage1))
check("shared Normal bank is 100 x 140", length(bank$predictive_scores) == 100L &&
  all(lengths(bank$predictive_scores) == 140L) && all(vapply(bank$predictive_scores,
    function(z) all(is.finite(z)), logical(1))))
check("support and planning-only exact planning values", isTRUE(all.equal(
  results$support$plan, results$planning_only$plan, tolerance = 0)),
  "Separate RDS reads reconstruct distinct fit environments; all saved values agree without tolerance.")
check("support and planning-only exact initial allocation identity",
  identical(results$support$implementation$allocation$initial, packet$initial_labels) &&
  identical(results$planning_only$implementation$allocation$initial, packet$initial_labels))
check("matching fitted PS/radius/bank identical", identical(packet$matching_plan$fit, bank$fit) &&
  identical(packet$matching_plan$score_radius, bank$score_radius) &&
  identical(packet$matching_plan$predictive_scores, bank$predictive_scores))
check("bank source logits independently projected", near(score(bank$fit, packet$data$stage1), bank$z_stage1) &&
  near(score(bank$fit, packet$data$historical), bank$z_historical))
manual_ess <- numeric(100L)
manual_sizes <- integer(100L)
match_ok <- TRUE
for (b in seq_len(100L)) {
  selected <- nearest(bank$predictive_scores[[b]], bank$z_historical,
    packet$data$historical$id, bank$score_radius)
  idx <- match(selected$ids, packet$data$historical$id)
  manual_ess[b] <- weight_info(bank$z_historical[idx])$ess
  manual_sizes[b] <- length(idx)
  match_ok <- match_ok && identical(selected$matches, packet$matching_plan$matches[[b]]$historical_id) &&
    identical(selected$ids, packet$matching_plan$draw_ids[[b]])
}
check("100 matching banks: nearest IDs/dedup independently reproduced", match_ok)
check("100 matching pool sizes and ESS independently reproduced",
  identical(manual_sizes, packet$matching_plan$draws$n_ec_unique) && near(manual_ess, packet$matching_plan$draws$ess))
check("matching Planning ESS and initial CC arithmetic", near(quantile(manual_ess, .5, type = 7L),
  packet$matching_plan$planning_ess) && packet$matching_plan$n_cc_plan ==
  max(ceiling(cfg$rho_min * cfg$M), ceiling(cfg$M - packet$matching_plan$planning_ess)))

for (method in methods) {
  r <- results[[method]]; im <- r$implementation; a <- r$analysis
  trial <- r$outcomes$trial
  history <- packet$data$historical
  check(paste(method, "baseline-only completed cohort and locked EC"),
    !"Y" %in% names(im$trial) && !"Y" %in% names(im$locked_ec))
  check(paste(method, "complete cohort/immutable lock verification"),
    sum(trial$arm == "E") == 140L && sum(trial$arm == "CC") == im$operation$n_cc_final &&
    identical(im$locked_ec$id, a$locked_ids) && isTRUE(a$input_integrity$lock_membership_verified) &&
    isTRUE(a$input_integrity$enrollment_target_verified))
  if (method != "rct_only") {
    check(paste(method, "explicit outcome-blind final review"),
      isTRUE(a$final_review$outcome_blind) && setequal(a$final_review$reviewed_ids, im$locked_ec$id))
    if (method == "planning_only") {
      ref <- im$trial; trigger <- nrow(ref)
      check("planning-only no reassessment and no top-up",
        is.na(im$allocation$trigger_index) && is.na(im$operation$ess) &&
        im$operation$n_cc_final == packet$support_plan$n_cc_plan &&
        identical(im$allocation$full, packet$initial_labels))
    } else {
      trigger <- im$allocation$trigger_index
      ref <- im$trial[seq_len(trigger), , drop = FALSE]
      e_n <- cumsum(im$allocation$initial == "E")
      c_n <- cumsum(im$allocation$initial == "CC")
      first <- which(e_n >= ceiling(cfg$kappa * cfg$M) &
        c_n >= ceiling(cfg$kappa * r$plan$n_cc_plan))[1L]
      check(paste(method, "first simultaneous checkpoint"), first == trigger &&
        sum(ref$arm == "E") == im$operation$n_e && sum(ref$arm == "CC") == im$operation$n_cc)
      required <- max(ceiling(cfg$rho_min * cfg$M), ceiling(cfg$M - im$operation$ec_credit))
      final <- min(cfg$M, max(im$operation$n_cc, r$plan$n_cc_plan, required))
      check(paste(method, "CC quota/top-up arithmetic"), im$operation$n_cc_req == required &&
        im$operation$n_cc_final == final)
    }
    opfit <- im$operation$fit
    zr <- score(opfit, ref); zh <- score(opfit, history)
    radius <- .2 * sqrt((sum((zr - mean(zr))^2) + sum((zh - mean(zh))^2)) /
      (length(zr) + length(zh) - 2L))
    if (method == "matching") {
      ids <- nearest(zr, zh, history$id, radius)$ids
      check("matching checkpoint nearest match details",
        identical(nearest(zr, zh, history$id, radius)$matches,
          im$checkpoint_matching$matches$historical_id))
    } else {
      idx <- which(zh >= min(zr) & zh <= max(zr) &
        vapply(zh, function(z) min(abs(z - zr)) <= radius, logical(1)))
      ids <- history$id[idx]
    }
    check(paste(method, "lock members independently reproduced"), identical(ids, im$locked_ec$id))
    expected_lock_ess <- weight_info(zh[match(ids, history$id)])$ess
    lock_ess <- if (method == "planning_only") im$ess_lock else im$operation$ess
    check(paste(method, "lock ESS independently reproduced"), near(expected_lock_ess, lock_ess))
    check(paste(method, "lock fit baseline sample sizes"), opfit$n_trial == nrow(ref) && opfit$n_historical == 230L)
    check(paste(method, "final fit Stage2 cohort/locked-EC sample sizes"),
      a$fit$n_trial == nrow(trial) && a$fit$n_historical == length(ids))
    ext <- r$outcomes$historical[match(a$locked_ids, r$outcomes$historical$id), , drop = FALSE]
    fw <- weight_info(score(a$fit, ext))
    omega <- min(fw$ess / (sum(trial$arm == "CC") + fw$ess), 1 - cfg$rho_min)
    p_ec <- weighted.mean(ext$Y, fw$weights)
    estimate <- mean(trial$Y[trial$arm == "E"]) -
      ((1 - omega) * mean(trial$Y[trial$arm == "CC"]) + omega * p_ec)
    check(paste(method, "final weights/ESS/mixing/ATE independently reproduced"),
      near(fw$weights, a$weights$weight) && near(fw$ess, a$ess_final) &&
      near(omega, a$omega_ec) && near(estimate, a$estimate))
    branch <- "hybrid"
  } else {
    check("RCT exact M:M/no EC/CC-only branch", sum(trial$arm == "CC") == 140L &&
      !length(a$locked_ids) && is.na(a$ess_final) && a$analysis_branch == "cc_only" &&
      near(a$estimate, mean(trial$Y[trial$arm == "E"]) - mean(trial$Y[trial$arm == "CC"])))
    branch <- "cc_only"
  }
  indices <- a$bootstrap_indices[[branch]]
  sizes <- c(E = sum(trial$arm == "E"), CC = sum(trial$arm == "CC"), EC = length(a$locked_ids))
  index_valid <- length(indices) == 100L && all(vapply(indices, function(draw) {
    all(vapply(names(sizes), function(nm) length(draw[[nm]]) == sizes[[nm]] &&
      all(draw[[nm]] >= 1L & draw[[nm]] <= sizes[[nm]]), logical(1)))
  }, logical(1)))
  check(paste(method, "100 saved bootstrap index sets preserve arm sizes and repeated observations"),
    index_valid && any(vapply(indices, function(draw) anyDuplicated(draw$E) > 0L &&
      anyDuplicated(draw$CC) > 0L, logical(1))))
  check(paste(method, "bootstrap SE/interval/p-value/decision arithmetic"),
    nrow(a$bootstrap) == 100L && all(a$bootstrap$valid) &&
    near(sd(a$bootstrap$estimate), a$se) &&
    near(a$estimate + c(-1, 1) * qnorm(.95) * a$se, c(a$ci_lower, a$ci_upper)) &&
    near(pnorm(-a$estimate / a$se), a$p_one_sided) &&
    a$phi2 == as.integer(a$p_one_sided < .05))
  fit_events <- Filter(function(e) identical(e$event, "source_fit_attempt"), r$audit$events)
  bootstrap_fits <- Filter(function(e) startsWith(e$stage, "bootstrap_hybrid_"), fit_events)
  accepted_fits <- Filter(function(e) isTRUE(e$details$accepted), bootstrap_fits)
  expected_fit_count <- if (method == "rct_only") 0L else 100L
  check(paste(method, "recorded accepted bootstrap refit count"),
    length(accepted_fits) == expected_fit_count &&
    length(unique(vapply(accepted_fits, `[[`, character(1), "stage"))) == expected_fit_count,
    paste(length(bootstrap_fits), "fit attempts;", length(accepted_fits), "accepted fits"))
}
check("all original audited files unchanged", identical(tools::md5sum(input_files), input_hash))
check("inspection generated no RNG state", !exists(".Random.seed", .GlobalEnv, inherits = FALSE))
write.csv(checks, file.path(root, "independent_design_checks.csv"), row.names = FALSE)
print(checks[!checks$passed, ], row.names = FALSE)
cat("Independent design arithmetic checks:", sum(checks$passed), "/", nrow(checks), "PASS\n")
stopifnot(all(checks$passed))
