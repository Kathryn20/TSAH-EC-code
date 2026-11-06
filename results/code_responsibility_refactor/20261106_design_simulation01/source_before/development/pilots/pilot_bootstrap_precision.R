# Conditional numerical pilot only; not calibration or independent validation.
# Source: manuscript 3862145, Section 6 and Supplement S3 numerical recovery.
# Existing point/PS/refit/truncation/mixing/fallback functions are not modified.

.pilot_bootstrap_hash <- function(x) {
  if (!exists(".simulation_signature", mode = "function")) {
    stop("Load the simulation helpers before the bootstrap precision pilot.", call. = FALSE)
  }
  .simulation_signature(x)
}

.pilot_bootstrap_budget <- function(x, name = "B_boot") {
  if (!is.numeric(x) || is.complex(x) || !length(x) || any(!is.finite(x)) ||
      any(x != floor(x)) || any(x < 2L | x > 500L)) {
    stop(name, " must contain integer pilot budgets in [2,500].", call. = FALSE)
  }
  as.integer(x)
}

.pilot_bootstrap_bank_slots <- function(draws, max_budget, branch) {
  slots <- data.frame(branch = rep(branch, max_budget), draw = seq_len(max_budget),
    attempted = rep(FALSE, max_budget), valid = rep(NA, max_budget),
    state = rep("not_attempted_after_stopped_bank", max_budget),
    reason = rep(NA_character_, max_budget), stringsAsFactors = FALSE)
  if (nrow(draws)) {
    slots$attempted[draws$draw] <- TRUE
    slots$valid[draws$draw] <- draws$valid
    slots$state[draws$draw] <- ifelse(draws$valid, "valid", "statistical_failure")
    slots$reason[draws$draw] <- draws$reason
  }
  slots
}

.validate_pilot_bootstrap_bank <- function(bank) {
  needed <- c("schema", "branch", "max_budget", "input_signature", "strata_sizes", "stream", "draws",
              "indices", "slots", "maximum_bank_result", "test_only", "bank_signature")
  if (!is.list(bank) || !identical(names(bank), needed) ||
      !identical(bank$schema, "tsah_bootstrap_precision_bank_v1") ||
      !isTRUE(bank$test_only) || !bank$branch %in% c("hybrid", "cc_only") ||
      !identical(bank$bank_signature,
        .pilot_bootstrap_hash(bank[setdiff(names(bank), "bank_signature")]))) {
    stop("Invalid or changed bootstrap precision bank.", call. = FALSE)
  }
  maximum <- .pilot_bootstrap_budget(bank$max_budget)
  if (length(maximum) != 1L) stop("One maximum bootstrap budget is required.", call. = FALSE)
  d <- bank$draws
  if (!is.data.frame(d) || !identical(names(d), names(prototype_empty_bootstrap())) ||
      nrow(d) > maximum || !identical(as.integer(d$draw), seq_len(nrow(d))) ||
      any(d$branch != bank$branch) || !is.logical(d$valid) || anyNA(d$valid) ||
      any(!is.finite(d$estimate[d$valid])) ||
      length(bank$indices) != nrow(d) ||
      (any(!d$valid) && (!identical(which(!d$valid), nrow(d)) ||
                         anyNA(d$reason[!d$valid]) || any(!nzchar(d$reason[!d$valid]))))) {
    stop("Bootstrap bank must preserve the original consecutive attempted draws and failure.", call. = FALSE)
  }
  if (nrow(d) < maximum && (!nrow(d) || all(d$valid))) {
    stop("A shortened bootstrap bank needs its original statistical failure row.", call. = FALSE)
  }
  if (!identical(bank$slots, .pilot_bootstrap_bank_slots(d, maximum, bank$branch))) {
    stop("Bootstrap bank requested/attempted slots changed.", call. = FALSE)
  }
  sizes <- bank$strata_sizes
  if (!is.numeric(sizes) || !identical(names(sizes), c("E", "CC", "EC")) ||
      any(!is.finite(sizes)) || any(sizes != floor(sizes)) || any(sizes[c("E", "CC")] < 1L) ||
      sizes[["EC"]] < 0L || (bank$branch == "cc_only" && sizes[["EC"]] != 0L)) {
    stop("Invalid fixed bootstrap stratum sizes.", call. = FALSE)
  }
  for (index in bank$indices) {
    if (!is.list(index) || !identical(names(index), names(sizes))) {
      stop("Bootstrap indices must retain all three named strata.", call. = FALSE)
    }
    for (stratum in names(sizes)) {
      values <- index[[stratum]]
      if (!is.numeric(values) || any(!is.finite(values)) || any(values != floor(values)) ||
          length(values) != sizes[[stratum]] || any(values < 1L | values > sizes[[stratum]])) {
        stop("Bootstrap index multiplicities or bounds changed.", call. = FALSE)
      }
    }
  }
  if (!identical(bank$maximum_bank_result$draws, bank$draws) ||
      !identical(bank$maximum_bank_result$indices, bank$indices)) {
    stop("Maximum-bank result differs from its stored observations.", call. = FALSE)
  }
  invisible(TRUE)
}

# Purpose: compute one maximum bank with the unchanged working bootstrap.
# Inputs: fixed completed E/CC and locked EC data, config, dedicated stream and
# branch. Output: every attempted draw/index plus explicit unattempted slots.
# The underlying kernel stops on its first statistical failure; no replacement.
pilot_bootstrap_bank <- function(trial, locked_ec, config, stream, branch,
                                 audit = NULL) {
  maximum <- .pilot_bootstrap_budget(config$B_boot)
  if (length(maximum) != 1L || !branch %in% c("hybrid", "cc_only")) {
    stop("Supply one maximum budget and a known bootstrap branch.", call. = FALSE)
  }
  validate_prototype_analysis_data(trial, locked_ec, config)
  result <- bootstrap_prototype_ate(trial, locked_ec, config, stream, branch, audit)
  payload <- list(schema = "tsah_bootstrap_precision_bank_v1", branch = branch,
    max_budget = maximum,
    input_signature = .pilot_bootstrap_hash(list(trial = trial, locked_ec = locked_ec,
      config = config[setdiff(names(config), "B_boot")])),
    strata_sizes = c(E = sum(trial$arm == "E"), CC = sum(trial$arm == "CC"),
      EC = if (branch == "hybrid") nrow(locked_ec) else 0L),
    stream = stream, draws = result$draws, indices = result$indices,
    slots = .pilot_bootstrap_bank_slots(result$draws, maximum, branch),
    maximum_bank_result = result, test_only = TRUE)
  payload$bank_signature <- .pilot_bootstrap_hash(payload)
  .validate_pilot_bootstrap_bank(payload)
  payload
}

# Purpose: apply the original bootstrap validity rule to one nested prefix.
# Input: sealed maximum bank and requested B_boot. Output: the kernel-compatible
# draw/index/SE/success result. Failure after a prefix cannot invalidate that
# shorter prefix; failure inside it cannot be discarded or replaced.
pilot_bootstrap_bank_prefix <- function(bank, B_boot) {
  .validate_pilot_bootstrap_bank(bank)
  requested <- .pilot_bootstrap_budget(B_boot)
  if (length(requested) != 1L || requested > bank$max_budget) {
    stop("Requested prefix exceeds its predeclared bootstrap bank.", call. = FALSE)
  }
  take <- bank$draws$draw <= requested
  draws <- bank$draws[take, , drop = FALSE]
  rownames(draws) <- NULL
  indices <- bank$indices[take]
  invalid <- which(!draws$valid)
  reason <- if (length(invalid)) draws$reason[invalid[1L]] else NULL
  se <- if (is.null(reason) && nrow(draws) == requested) stats::sd(draws$estimate) else NA_real_
  if (is.null(reason) && nrow(draws) != requested) {
    stop("A requested bootstrap prefix has missing observations without a recorded failure.", call. = FALSE)
  }
  if (is.null(reason) && (!is.finite(se) || se <= 0)) {
    reason <- paste0(bank$branch, " bootstrap SE is nonfinite or nonpositive.")
  }
  list(draws = draws, indices = indices, se = se,
       successful = is.null(reason), failure_reason = reason)
}

# Purpose: compare numerical budgets on one frozen completed dataset.
# Inputs: E/CC outcomes, immutable locked EC outcomes, fixed config/review, one
# independent hybrid/CC stream pair and a fixed increasing budget vector.
# Output: original analyzer outputs by budget, lazy branch banks, events and
# conditional differences. No recruitment, EC selection or oracle weighting.
pilot_analyze_bootstrap_prefixes <- function(trial, locked_ec, config, streams,
    budgets = c(100L, 250L, 500L), ec_eligible = TRUE, final_review = NULL,
    audit = NULL) {
  budgets <- .pilot_bootstrap_budget(budgets, "budgets")
  if (anyDuplicated(budgets) || is.unsorted(budgets, strictly = TRUE)) {
    stop("Bootstrap pilot budgets must be unique and increasing.", call. = FALSE)
  }
  maximum <- max(budgets)
  maximum_config <- config; maximum_config$B_boot <- maximum
  validate_prototype_analysis_data(trial, locked_ec, maximum_config)
  resolve_prototype_final_review(final_review, locked_ec$id, ec_eligible,
                                 require_explicit = TRUE)
  if (!is.list(streams) || !all(c("bootstrap_hybrid", "bootstrap_cc") %in% names(streams))) {
    stop("Both dedicated bootstrap streams are required.", call. = FALSE)
  }
  # The existing helper validates each full L'Ecuyer state and restores caller RNG.
  with_prototype_rng(streams$bootstrap_hybrid, NULL)
  with_prototype_rng(streams$bootstrap_cc, NULL)
  if (identical(streams$bootstrap_hybrid, streams$bootstrap_cc)) {
    stop("Hybrid and CC bootstrap must use distinct component states.", call. = FALSE)
  }
  frozen_input <- list(trial = trial, locked_ec = locked_ec,
    config = config[setdiff(names(config), "B_boot")],
    ec_eligible = ec_eligible, final_review = final_review)
  frozen_identity <- list(signature = .pilot_bootstrap_hash(frozen_input),
    trial_signature = .pilot_bootstrap_hash(trial),
    locked_ec_signature = .pilot_bootstrap_hash(locked_ec),
    review_signature = .pilot_bootstrap_hash(final_review),
    config_signature = .pilot_bootstrap_hash(frozen_input$config),
    locked_ids = locked_ec$id, n_e = sum(trial$arm == "E"),
    n_cc = sum(trial$arm == "CC"), n_locked_ec = nrow(locked_ec), M = config$M)
  bank_store <- new.env(parent = emptyenv())
  bank_audits <- list(); bank_audit_envs <- list(); analysis_audits <- list(); analyses <- list()
  timing_rows <- list(); bank_requests <- list()
  phase <- list(stage = "analysis_preparation", B_boot = NA_integer_, branch = NA_character_)
  started <- proc.time()[["elapsed"]]
  provider <- function(trial, external, config, stream, branch, audit = NULL,
                         faults = list()) {
    if (length(faults)) stop("Actual precision pilot does not accept fault injection.", call. = FALSE)
    expected_stream <- streams[[if (branch == "hybrid") "bootstrap_hybrid" else "bootstrap_cc"]]
    input_signature <- .pilot_bootstrap_hash(list(trial = trial, locked_ec = external,
      config = config[setdiff(names(config), "B_boot")]))
    expected_input <- .pilot_bootstrap_hash(list(trial = frozen_input$trial,
      locked_ec = frozen_input$locked_ec, config = frozen_input$config))
    if (!identical(stream, expected_stream) || !identical(input_signature, expected_input)) {
      stop("Bootstrap provider received changed data, rules or component stream.", call. = FALSE)
    }
    if (!exists(branch, envir = bank_store, inherits = FALSE)) {
      maximum_config <- config; maximum_config$B_boot <- maximum
      bank_audit <- new_prototype_audit(maximum_config)
      bank_audit_envs[[branch]] <<- bank_audit
      phase <<- list(stage = "maximum_bank", B_boot = maximum, branch = branch)
      begin <- proc.time()[["elapsed"]]
      bank <- pilot_bootstrap_bank(trial, external, maximum_config, stream, branch, bank_audit)
      elapsed <- proc.time()[["elapsed"]] - begin
      assign(branch, bank, envir = bank_store)
      bank_audits[[branch]] <<- bank_audit$events
      timing_rows[[length(timing_rows) + 1L]] <<- data.frame(kind = "maximum_bank",
        branch = branch, B_boot = maximum, elapsed_sec = elapsed,
        bank_generation_sec = elapsed, nonbank_analysis_sec = 0,
        includes_new_shared_maximum_bank = TRUE)
    }
    bank <- get(branch, envir = bank_store, inherits = FALSE)
    prefix <- pilot_bootstrap_bank_prefix(bank, config$B_boot)
    bank_requests[[length(bank_requests) + 1L]] <<- data.frame(branch = branch,
      B_boot = as.integer(config$B_boot), requested = as.integer(config$B_boot),
      attempted = nrow(prefix$draws), valid = sum(prefix$draws$valid),
      unattempted = as.integer(config$B_boot) - nrow(prefix$draws),
      successful = prefix$successful,
      failure_reason = if (is.null(prefix$failure_reason)) NA_character_ else prefix$failure_reason,
      index_signature = .pilot_bootstrap_hash(prefix$indices), stringsAsFactors = FALSE)
    audit_event(audit, "bootstrap_precision", "nested_prefix_used", list(
      branch = branch, requested = config$B_boot, attempted = nrow(prefix$draws),
      successful = prefix$successful, bank_signature = bank$bank_signature))
    prefix
  }
  # Only this local copy resolves bootstrap calls through the bank provider.
  # Other lexical/global bindings and the original analysis function are intact.
  local_bindings <- new.env(parent = environment(analyze_stage2))
  local_bindings$bootstrap_prototype_ate <- provider
  analyzer <- analyze_stage2
  environment(analyzer) <- local_bindings
  tryCatch({
    for (budget in budgets) {
      one_config <- config; one_config$B_boot <- budget
      one_audit <- new_prototype_audit(one_config)
      phase <- list(stage = "analysis_prefix", B_boot = budget, branch = NA_character_)
      begin <- proc.time()[["elapsed"]]
      previous_timing_count <- length(timing_rows)
      one <- analyzer(trial, locked_ec, one_config, streams, one_audit,
        ec_eligible = ec_eligible, final_review = final_review)
      if (!identical(one$locked_ids, frozen_identity$locked_ids) ||
          !identical(.pilot_bootstrap_hash(list(trial = trial, locked_ec = locked_ec,
            config = config[setdiff(names(config), "B_boot")], ec_eligible = ec_eligible,
            final_review = final_review)), frozen_identity$signature)) {
        stop("Precision analysis changed the frozen dataset/review or locked membership.", call. = FALSE)
      }
      key <- as.character(budget)
      analyses[[key]] <- one
      analysis_audits[[key]] <- one_audit$events
      elapsed <- proc.time()[["elapsed"]] - begin
      new_timing_indices <- if (length(timing_rows) > previous_timing_count) {
        seq.int(previous_timing_count + 1L, length(timing_rows))
      } else integer()
      bank_elapsed <- sum(vapply(timing_rows[new_timing_indices], function(x) {
        if (identical(x$kind, "maximum_bank")) x$elapsed_sec else 0
      }, numeric(1)))
      timing_rows[[length(timing_rows) + 1L]] <- data.frame(kind = "analysis_prefix",
        branch = one$analysis_branch, B_boot = budget,
        elapsed_sec = elapsed, bank_generation_sec = bank_elapsed,
        nonbank_analysis_sec = max(0, elapsed - bank_elapsed),
        includes_new_shared_maximum_bank = bank_elapsed > 0)
      audit_event(audit, "bootstrap_precision", "budget_completed", list(
        B_boot = budget, analysis_branch = one$analysis_branch, phi2 = one$phi2,
        fixed_input_signature = frozen_identity$signature))
    }
    summary <- do.call(rbind, lapply(names(analyses), function(key) {
      one <- analyses[[key]]
      data.frame(B_boot = as.integer(key), estimate = one$estimate, se = one$se,
        ci_lower = one$ci_lower, ci_upper = one$ci_upper,
        p_one_sided = one$p_one_sided, phi2 = one$phi2, ci_available = one$ci_available,
        analysis_status = one$analysis_status, analysis_branch = one$analysis_branch,
        fallback_reason = one$fallback_reason, ess_final = one$ess_final,
        attempted_hybrid = sum(one$bootstrap$branch == "hybrid"),
        attempted_cc = sum(one$bootstrap$branch == "cc_only"),
        valid_hybrid = sum(one$bootstrap$branch == "hybrid" & one$bootstrap$valid),
        valid_cc = sum(one$bootstrap$branch == "cc_only" & one$bootstrap$valid),
        fixed_input_signature = frozen_identity$signature, stringsAsFactors = FALSE)
    }))
    rownames(summary) <- NULL
    summary$se_difference_from_largest <- summary$se - summary$se[nrow(summary)]
    summary$ci_width <- summary$ci_upper - summary$ci_lower
    summary$ci_width_difference_from_largest <- summary$ci_width - summary$ci_width[nrow(summary)]
    summary$decision_differs_from_largest <- summary$phi2 != summary$phi2[nrow(summary)]
    sources <- c("R/design/prototype_analysis.R", "R/design/prototype_source.R", "development/pilots/pilot_bootstrap_precision.R")
    output <- list(schema = "tsah_bootstrap_precision_pilot_v1", budgets = budgets,
      frozen_identity = frozen_identity, streams = streams, analyses = analyses,
      summary = summary, branch_banks = as.list(bank_store),
      bank_requests = if (length(bank_requests)) do.call(rbind, bank_requests) else data.frame(),
      bank_audits = bank_audits, analysis_audits = analysis_audits,
      timings = if (length(timing_rows)) do.call(rbind, timing_rows) else data.frame(),
      elapsed_sec = proc.time()[["elapsed"]] - started,
      timing_interpretation = paste("Maximum banks are generated once and shared across prefixes;",
        "prefix total includes any newly generated maximum banks. These are not standalone per-budget runtimes."),
      source_fingerprints = data.frame(path = sources, md5 = unname(tools::md5sum(sources))),
      test_only = TRUE, mode = "bootstrap_precision_pilot", calibration_run = FALSE,
      independent_validation_run = FALSE,
      interpretation = "Conditional numerical variation on fixed completed data, not independent replicates or precision certification.")
    output$integrity_signature <- .pilot_bootstrap_hash(output)
    output
  }, error = function(error) {
    stop(structure(list(message = paste0("Bootstrap precision pilot stopped: ", conditionMessage(error)),
      call = NULL, parent = error,
      partial_output = list(frozen_identity = frozen_identity, budgets = budgets,
        phase = phase, frozen_input = frozen_input, streams = streams,
        branch_banks = as.list(bank_store), bank_requests = bank_requests,
        analyses = analyses, bank_audits = lapply(bank_audit_envs, function(x) x$events),
        analysis_audits = analysis_audits,
        timings = timing_rows, statistical_decision_assigned_for_error = FALSE)),
      class = c("tsah_bootstrap_precision_error", "error", "condition")))
  })
}
