# One fixed-input replicate and its reproducible audit packet. No outer loop.

run_fixed_input_replicate <- function(config = prototype_config(),
                                      fault_controls = list(), test_mode = FALSE,
                                      failure_dir = "results/prototype_failures") {
  validate_prototype_config(config)
  require_prototype_dependencies()
  if (!is.list(fault_controls) || !is.logical(test_mode) ||
      length(test_mode) != 1L || is.na(test_mode)) {
    stop("Invalid fault-control or test-mode arguments.", call. = FALSE)
  }
  if (length(fault_controls) && !test_mode) {
    stop("Fault injection is permitted only with explicit test_mode=TRUE.", call. = FALSE)
  }
  if (config$x <= config$r_L || config$x >= config$r_U) {
    stop("The fixed-input Stage 2 debug example requires a continuation x.", call. = FALSE)
  }
  streams <- make_prototype_streams(config$seed)
  audit <- new_prototype_audit(config)
  context <- new.env(parent = emptyenv())
  timings <- numeric()
  stage <- function(name, expr) {
    start <- proc.time()[["elapsed"]]
    audit_event(audit, name, "stage_started")
    value <- eval(substitute(expr), envir = parent.frame())
    elapsed <- proc.time()[["elapsed"]] - start
    timings[[name]] <<- elapsed
    audit_event(audit, name, "stage_completed", list(elapsed_sec = elapsed))
    value
  }
  audit_event(audit, "replicate", "started", list(
    run_type = config$run_type, supplied_x = config$x, supplied_M = config$M,
    scenario = config$scenario, test_mode = test_mode,
    fault_controls = fault_controls, manuscript_commit = config$manuscript_commit,
    calibration_claim = FALSE))
  tryCatch({
    context$data <- stage("generate_data", generate_prototype_data(config, streams, audit))
    context$plan <- stage("ec_planning", plan_ec_information(
      context$data$stage1, context$data$historical, config,
      streams$planning_prediction, audit, fault_controls))
    context$implementation <- stage("stage2_implementation", implement_stage2(
      context$data, context$plan, config, streams, audit, fault_controls))
    # Outcome objects do not exist during either EC planning or reassessment.
    context$outcomes <- stage("outcome_generation", draw_prototype_outcomes(
      context$implementation, context$data$historical, context$data$truth,
      config, streams, audit))
    index <- match(context$implementation$locked_ec$id, context$outcomes$historical$id)
    if (anyNA(index)) stop("Locked IDs disappeared before final analysis.", call. = FALSE)
    locked_outcomes <- context$outcomes$historical[index, , drop = FALSE]
    context$analysis <- stage("final_analysis", analyze_stage2(
      context$outcomes$trial, locked_outcomes, config, streams, audit,
      ec_eligible = context$implementation$ec_eligible, faults = fault_controls))
    if (!identical(locked_outcomes$id, context$implementation$locked_ec$id)) {
      stop("EC membership changed after lock.", call. = FALSE)
    }
    if (length(context$analysis$phi2) != 1L || is.na(context$analysis$phi2) ||
        !context$analysis$phi2 %in% c(0, 1)) {
      stop("A completed replicate must have a known final decision.", call. = FALSE)
    }
    audit_event(audit, "replicate", "completed", list(
      phi2 = context$analysis$phi2, analysis_status = context$analysis$analysis_status,
      n_e = sum(context$outcomes$trial$arm == "E"),
      n_cc = sum(context$outcomes$trial$arm == "CC"),
      n_new = config$n_S + nrow(context$outcomes$trial),
      unknown_decision = FALSE))
    list(config = config, streams = streams, data = context$data,
         plan = context$plan, implementation = context$implementation,
         outcomes = context$outcomes, analysis = context$analysis,
         audit = list(config = config, events = audit$events),
         timings = timings, run_status = "completed", test_mode = test_mode)
  }, error = function(e) {
    audit_event(audit, "replicate", "execution_error", list(
      condition_class = class(e), message = conditionMessage(e),
      no_statistical_decision_assigned = TRUE))
    dir.create(failure_dir, recursive = TRUE, showWarnings = FALSE)
    path <- file.path(failure_dir, paste0("seed_", config$seed, "_",
      format(Sys.time(), "%Y%m%dT%H%M%OS3"), "_", Sys.getpid(), ".rds"))
    saveRDS(list(config = config, streams = streams, completed_context = as.list(context),
                 audit = list(config = config, events = audit$events), timings = timings,
                 error = list(class = class(e), message = conditionMessage(e)),
                 run_status = "execution_error", session = sessionInfo()), path)
    message("Execution stopped; same-seed recovery snapshot: ", normalizePath(path))
    stop(e)
  })
}

prototype_replicate_summary <- function(result) {
  a <- result$analysis
  list(
    run_type = result$config$run_type, run_status = result$run_status,
    manuscript_commit = result$config$manuscript_commit,
    scenario = result$config$scenario, seed = result$config$seed,
    n_S = result$config$n_S, x = result$config$x, M = result$config$M,
    B = result$config$B, B_boot = result$config$B_boot,
    planning_ess = result$plan$planning_ess,
    planning_credit = result$plan$ec_credit, n_cc_plan = result$plan$n_cc_plan,
    planning_status = result$plan$status,
    operation = result$implementation$operation[c(
      "n_e", "n_cc", "ess", "ec_credit", "n_cc_req", "n_cc_final",
      "screening_available", "status", "reason", "ec_eligible")],
    n_e = sum(result$outcomes$trial$arm == "E"),
    n_cc = sum(result$outcomes$trial$arm == "CC"),
    n_locked_ec = nrow(result$implementation$locked_ec),
    ec_eligible = result$implementation$ec_eligible,
    n_new = result$config$n_S + nrow(result$outcomes$trial),
    true_ate = result$data$truth$tau,
    estimate = a$estimate, se = a$se,
    ci_lower = a$ci_lower, ci_upper = a$ci_upper,
    nominal_ci_level = 1 - 2 * result$config$alpha_star,
    p_one_sided = a$p_one_sided, phi2 = a$phi2,
    ci_available = a$ci_available, analysis_status = a$analysis_status,
    fallback_reason = a$fallback_reason, ess_final = a$ess_final,
    ess_final_status = a$ess_final_status,
    omega_ec = a$omega_ec, timings_sec = as.list(result$timings),
    interpretation = paste("One debug replicate only; not conditional q_j,",
                           "power, coverage, calibration or validation evidence.")
  )
}

# Purpose: persist complete inputs, random streams, outputs and event evidence.
# All model objects and resample indices are in RDS; JSON/CSVs are reviewable.
write_replicate_audit <- function(result, path, overwrite = FALSE) {
  if (!is.list(result) || !identical(result$run_status, "completed")) {
    stop("Only a completed replicate can produce a completed audit packet.", call. = FALSE)
  }
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)) {
    stop("Supply an output directory.", call. = FALSE)
  }
  if (dir.exists(path) && length(list.files(path, all.files = TRUE, no.. = TRUE)) &&
      !isTRUE(overwrite)) {
    stop("Output directory is not empty; choose a new path or explicit overwrite=TRUE.",
         call. = FALSE)
  }
  dir.create(path, recursive = TRUE, showWarnings = FALSE)
  path <- normalizePath(path)
  json <- function(x, name) jsonlite::write_json(x, file.path(path, name),
    pretty = TRUE, auto_unbox = TRUE, na = "null", null = "null", digits = 16)
  csv <- function(x, name) utils::write.csv(x, file.path(path, name), row.names = FALSE,
                                           na = "")
  # The operational fitted object is persisted in RDS, not coerced to JSON.
  summary <- prototype_replicate_summary(result)
  summary$operation$fit <- NULL
  json(result$config, "config.json")
  json(result$streams, "rng_streams.json")
  json(result$audit$events, "audit_events.json")
  json(summary, "summary.json")
  json(result$implementation$allocation, "allocation.json")
  json(result$plan$draw_ids, "planning_draw_ids.json")
  json(result$analysis$bootstrap_indices, "bootstrap_indices.json")
  csv(result$data$stage1, "stage1_baselines.csv")
  csv(result$data$historical, "historical_baselines.csv")
  csv(result$data$trial_candidates, "trial_candidate_baselines.csv")
  csv(result$outcomes$trial, "trial_completed.csv")
  csv(result$outcomes$historical, "historical_completed.csv")
  csv(data.frame(id = result$implementation$locked_ec$id), "locked_ec_ids.csv")
  csv(result$plan$draws, "planning_draws.csv")
  csv(result$analysis$weights, "final_weights.csv")
  csv(result$analysis$bootstrap, "bootstrap_draws.csv")
  csv(data.frame(stage = names(result$timings), elapsed_sec = unname(result$timings)),
      "stage_timings.csv")
  if (!is.null(result$analysis$balance)) {
    csv(result$analysis$balance, "final_balance.csv")
  } else if (isTRUE(overwrite) && file.exists(file.path(path, "final_balance.csv"))) {
    # This is an owned optional artifact, not a clinical data deletion.
    unlink(file.path(path, "final_balance.csv"))
  }
  saveRDS(result, file.path(path, "replicate.rds"), version = 3)
  writeLines(capture.output(sessionInfo()), file.path(path, "session_info.txt"))
  packages <- c("jsonlite", "brglm2", "detectseparation")
  csv(data.frame(package = packages, version = vapply(packages,
    function(p) as.character(utils::packageVersion(p)), character(1))),
    "dependency_versions.csv")
  source_paths <- c(list.files("R", pattern = "\\.R$", full.names = TRUE),
                    "docs/FIXED_INPUT_PROTOTYPE_SPEC.md")
  csv(data.frame(path = source_paths,
                 md5 = unname(tools::md5sum(source_paths))), "source_checksums.csv")
  writeLines(c(
    "# Fixed-input debugging audit",
    "",
    sprintf("Inputs: n_S=%d, x=%d, M=%d, scenario=%s, seed=%d.",
      result$config$n_S, result$config$x, result$config$M,
      result$config$scenario, result$config$seed),
    "",
    sprintf("Debug controls: B=%d, B_boot=%d. No outer replicate loop was run.",
      result$config$B, result$config$B_boot),
    "This packet does not estimate q_j, Type I error, power, bias or coverage.",
    "Stage 1 baselines were unconditional and x was supplied separately.",
    "Outcomes were generated only after outcome-blind recruitment and EC lock.",
    "",
    "Read summary.json first; audit_events.json contains ordered decisions/fits.",
    "replicate.rds retains all stage snapshots, model objects and bootstrap indices.",
    "rng_streams.json and source_checksums.csv support same-data/same-code replay.",
    "Use R/load_fixed_input_prototype.R before readRDS() to inspect the packet.",
    "No-valid-inference is a known no-positive decision, not a valid non-rejection.",
    "Execution errors stop and save a separate recovery snapshot; they are not outcomes."
  ), file.path(path, "README.md"))
  files <- list.files(path, full.names = TRUE)
  files <- files[basename(files) != "artifact_manifest.csv"]
  csv(data.frame(file = basename(files), bytes = file.info(files)$size,
                 md5 = unname(tools::md5sum(files))), "artifact_manifest.csv")
  invisible(list(path = path, summary = file.path(path, "summary.json"),
                 audit = file.path(path, "audit_events.json"),
                 replicate = file.path(path, "replicate.rds")))
}
