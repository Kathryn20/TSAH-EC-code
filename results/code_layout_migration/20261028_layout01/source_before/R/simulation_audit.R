# Persistence only: this module neither generates trial data nor changes any
# design decision. Complete-trial packets use new paths and never overwrite the
# fixed-input or prior design-delivery audit directories.

.complete_audit_protected_names <- c("fixed_input_prototype", "prototype_verification",
                                      "design_batch2", "prototype_delivery")

# Resolve an existing ancestor before appending new components. This detects a
# symlink alias into a protected history directory even when the output leaf
# does not yet exist. No directory is created by this helper.
.complete_audit_canonical_path <- function(path) {
  if (!is.character(path) || length(path) != 1L || is.na(path) ||
      !nzchar(trimws(path))) stop("Supply one nonempty audit directory.", call. = FALSE)
  path <- path.expand(path)
  if (!startsWith(path, "/")) path <- file.path(getwd(), path)
  cursor <- path
  suffix <- character()
  repeat {
    link <- Sys.readlink(cursor)
    if (dir.exists(cursor) || file.exists(cursor) ||
        (!is.na(link) && nzchar(link))) break
    parent <- dirname(cursor)
    if (identical(parent, cursor)) {
      stop("Cannot resolve an existing output ancestor.", call. = FALSE)
    }
    suffix <- c(basename(cursor), suffix)
    cursor <- parent
  }
  if (!dir.exists(cursor)) {
    stop("An output ancestor is not an existing directory.", call. = FALSE)
  }
  base <- normalizePath(cursor, winslash = "/", mustWork = TRUE)
  for (part in suffix) {
    if (part == ".") next
    base <- if (part == "..") dirname(base) else file.path(base, part)
  }
  base
}

.complete_audit_directory <- function(path, must_be_new = TRUE) {
  resolved <- .complete_audit_canonical_path(path)
  components <- strsplit(resolved, "/", fixed = TRUE)[[1L]]
  protected_component <- vapply(components, function(component) {
    any(vapply(.complete_audit_protected_names, function(name) {
      identical(component, name) || startsWith(component, paste0(name, "_"))
    }, logical(1)))
  }, logical(1))
  if (any(protected_component)) {
    stop("Complete-trial audit output cannot use a protected historical directory.",
         call. = FALSE)
  }
  # Also protect a history root whose own path is a symlink to a differently
  # named location; canonical component matching alone would miss that case.
  for (name in .complete_audit_protected_names) {
    historical <- file.path(getwd(), "results", name)
    if (dir.exists(historical)) {
      historical <- normalizePath(historical, winslash = "/", mustWork = TRUE)
      if (identical(resolved, historical) || startsWith(resolved, paste0(historical, "/"))) {
        stop("Complete-trial audit output resolves inside protected history.", call. = FALSE)
      }
    }
  }
  original_link <- Sys.readlink(path.expand(path))
  exists <- file.exists(resolved) || dir.exists(resolved) ||
    (!is.na(original_link) && nzchar(original_link))
  if (must_be_new && exists) {
    stop("Audit output must be an entirely new directory; overwriting is forbidden.",
         call. = FALSE)
  }
  if (!must_be_new && exists && !dir.exists(resolved)) {
    stop("Failure audit destination is not a directory.", call. = FALSE)
  }
  resolved
}

# JSON is a reviewable projection. Exact model objects, closures, classes and
# resample indices remain in the authoritative RDS snapshot.
.complete_audit_json_safe <- function(x) {
  if (is.function(x)) {
    return(list(object_type = "function", definition = paste(deparse(x), collapse = "\n"),
                environment = environmentName(environment(x))))
  }
  if (is.environment(x)) {
    return(list(object_type = "environment", name = environmentName(x),
                qualification = "Exact object is retained in replicate.rds."))
  }
  if (inherits(x, "formula") || is.language(x) || is.pairlist(x)) {
    return(list(object_type = class(x)[1L], definition = paste(deparse(x), collapse = "\n")))
  }
  if (is.factor(x)) return(as.character(x))
  if (inherits(x, "POSIXt") || inherits(x, "Date")) return(as.character(x))
  if (is.data.frame(x)) {
    out <- lapply(x, .complete_audit_json_safe)
    return(as.data.frame(out, stringsAsFactors = FALSE, optional = TRUE))
  }
  if (is.list(x)) return(lapply(x, .complete_audit_json_safe))
  x
}

.validate_complete_audit_result <- function(result) {
  if (!is.list(result) || !identical(result$run_type, "single_complete_trial_debug") ||
      !identical(result$run_status, "completed")) {
    stop("A completed single_complete_trial_debug result is required.", call. = FALSE)
  }
  required <- c("design_spec", "scenario_spec", "run_spec", "target_rule", "streams",
                "data", "gate", "record", "audit", "timings")
  if (!all(required %in% names(result)) || !is.list(result$record) ||
      is.null(names(result$record)) || anyDuplicated(names(result$record))) {
    stop("Complete-trial result settings/record are incomplete.", call. = FALSE)
  }
  # Persistence must independently bind the reported path to the same frozen
  # planning rule/specifications accepted by the trial runner. A self-consistent
  # record and gate are insufficient when both were changed after execution.
  planning <- validate_complete_trial_inputs(result$target_rule, result$design_spec,
    result$scenario_spec, result$run_spec)
  record <- result$record
  required_record <- c("path", "x", "M", "n_e", "n_cc", "n_cc_plan", "n_cc_final",
                       "n_new", "n_locked_ec", "phi2", "phi_pos", "ess_plan", "ess_op",
                       "ess_final", "analysis_status", "decision_status", "stage2_started",
                       "stage1_positive", "stage2_positive", "target_status", "rule_id",
                       "manuscript_commit")
  if (!all(required_record %in% names(record))) {
    stop("Complete-trial record lacks required path/count/decision/status fields.", call. = FALSE)
  }
  n_s <- record[["n_s"]]
  if (is.null(n_s)) n_s <- record[["n_S"]]
  count <- function(x, name, positive = FALSE) {
    if (!is.numeric(x) || is.complex(x) || length(x) != 1L || !is.finite(x) ||
        x != floor(x) || x < as.integer(positive)) {
      stop(name, " must be one valid count.", call. = FALSE)
    }
  }
  count(n_s, "record$n_s", TRUE)
  for (name in c("x", "n_e", "n_cc", "n_cc_final", "n_new", "n_locked_ec")) {
    count(record[[name]], paste0("record$", name))
  }
  paths <- c("stage1_futility", "stage1_early_positive", "continuation_M0", "stage2_completed")
  if (!is.character(record$path) || length(record$path) != 1L ||
      is.na(record$path) || !record$path %in% paths ||
      !identical(record$decision_status, "known") ||
      !is.numeric(record$phi_pos) || length(record$phi_pos) != 1L ||
      is.na(record$phi_pos) || !record$phi_pos %in% c(0, 1)) {
    stop("A completed trial must have a supported path and known positive decision.", call. = FALSE)
  }
  stage1 <- result$data[["stage1"]]
  if (!is.data.frame(stage1) || nrow(stage1) != n_s ||
      !all(c("id", paste0("X", 1:6), "Y", "response_probability") %in% names(stage1)) ||
      !is.character(stage1$id) || anyNA(stage1$id) || any(!nzchar(stage1$id)) ||
      anyDuplicated(stage1$id) ||
      !all(vapply(stage1[paste0("X", 1:6)], is.numeric, logical(1))) ||
      any(!is.finite(as.matrix(stage1[paste0("X", 1:6)]))) ||
      !is.numeric(stage1$Y) || is.complex(stage1$Y) || !is.null(dim(stage1$Y)) ||
      length(stage1$Y) != n_s || anyNA(stage1$Y) || any(!stage1$Y %in% c(0, 1)) ||
      sum(stage1$Y) != record$x || !is.numeric(stage1$response_probability) ||
      is.complex(stage1$response_probability) || !is.null(dim(stage1$response_probability)) ||
      length(stage1$response_probability) != n_s ||
      any(!is.finite(stage1$response_probability)) ||
      any(stage1$response_probability < 0 | stage1$response_probability > 1)) {
    stop("Stage 1 audit must retain the complete joint X/Y/probability data matching x.",
         call. = FALSE)
  }
  scalar_na <- function(x) is.atomic(x) && length(x) == 1L && is.na(x)
  canonical_gate <- stage1_gate(sum(stage1$Y), planning$n_S, planning$r_L, planning$r_U)
  if (n_s != planning$n_S || record$x != canonical_gate$x ||
      !identical(result$gate, canonical_gate) ||
      !identical(record$rule_id, result$target_rule$rule_id) ||
      !identical(record$manuscript_commit, result$design_spec$manuscript_commit)) {
    stop("The Stage 1 gate, enrollment or record provenance disagrees with actual Y and the frozen design.",
         call. = FALSE)
  }
  canonical_target <- if (canonical_gate$is_continuation) query_target_size(
    result$target_rule, canonical_gate$x, result$design_spec$planning_config,
    result$design_spec$manuscript_commit) else NULL
  if (!identical(result$target, canonical_target)) {
    stop("The saved target lookup disagrees with the frozen mapping or was queried after a Stage 1 stop.",
         call. = FALSE)
  }
  started <- !is.null(canonical_target) && canonical_target$M > 0L
  expected_path <- if (canonical_gate$early_positive) "stage1_early_positive" else if (
    !canonical_gate$is_continuation) "stage1_futility" else if (started) {
    "stage2_completed"
  } else "continuation_M0"
  expected_M <- if (is.null(canonical_target)) NA_integer_ else canonical_target$M
  expected_stage1_positive <- as.integer(canonical_gate$early_positive)
  expected_stage2_positive <- if (started) record$phi2 else 0L
  if (!identical(record$path, expected_path) ||
      !identical(record$stage2_started, started) ||
      !isTRUE(all.equal(record$stage1_positive, expected_stage1_positive, tolerance = 0)) ||
      !isTRUE(all.equal(record$stage2_positive, expected_stage2_positive, tolerance = 0)) ||
      !isTRUE(all.equal(record$phi_pos, expected_stage1_positive + expected_stage2_positive, tolerance = 0)) ||
      (!is.null(canonical_target) && !isTRUE(all.equal(record$M, expected_M, tolerance = 0))) ||
      (is.null(canonical_target) && !scalar_na(record$M)) ||
      !identical(record$target_status, if (is.null(canonical_target)) "not_queried" else canonical_target$status)) {
    stop("The recorded trial path, M or decision flags disagree with the actual gate/frozen lookup.",
         call. = FALSE)
  }
  if (record$path != "stage2_completed") {
    if (!scalar_na(record$phi2) ||
        any(!vapply(record[c("ess_plan", "ess_op", "ess_final")], scalar_na, logical(1))) ||
        !scalar_na(record$n_cc_plan) || record$n_e != 0 || record$n_cc != 0 ||
        record$n_cc_final != 0 || record$n_new != n_s ||
        any(!vapply(result[c("plan", "implementation", "outcomes", "analysis")],
                    is.null, logical(1)))) {
      stop("Not-run Stage 2 must retain NA inference/ESS and zero actual new Stage 2 enrollment.",
           call. = FALSE)
    }
    if (record$path == "continuation_M0") {
      if (!is.numeric(record$M) || length(record$M) != 1L ||
          is.na(record$M) || record$M != 0 || record$phi_pos != 0) {
        stop("continuation_M0 must retain M=0 and no positive decision.", call. = FALSE)
      }
    } else if (!scalar_na(record$M) ||
               record$phi_pos != as.integer(record$path == "stage1_early_positive")) {
      stop("Stage 1 stopping paths have no selected M and the corresponding known decision.",
           call. = FALSE)
    }
  } else {
    count(record$M, "record$M", TRUE)
    if (!is.numeric(record$phi2) || length(record$phi2) != 1L || is.na(record$phi2) ||
        !record$phi2 %in% c(0, 1) || record$phi_pos != record$phi2 ||
        record$n_e != record$M || record$n_cc != record$n_cc_final ||
        record$n_new != n_s + record$n_e + record$n_cc ||
        is.null(result$implementation) || is.null(result$outcomes) || is.null(result$analysis)) {
      stop("Completed Stage 2 record does not match recruitment or its known final decision.",
           call. = FALSE)
    }
    observed <- result$outcomes[["trial"]]
    locked <- result$implementation[["locked_ec"]]
    if (!is.data.frame(observed) || !"arm" %in% names(observed) ||
        anyNA(observed$arm) || any(!observed$arm %in% c("E", "CC")) ||
        sum(observed$arm == "E") != record$n_e ||
        sum(observed$arm == "CC") != record$n_cc ||
        !is.data.frame(locked) || nrow(locked) != record$n_locked_ec ||
        !isTRUE(all.equal(result$analysis$phi2, record$phi2)) ||
        !identical(result$analysis$analysis_status, record$analysis_status)) {
      stop("Completed trial data/analysis disagree with the supplied record.", call. = FALSE)
    }
  }
  invisible(n_s)
}

# Purpose: save a single completed joint-Stage-1 trial without changing its data.
# Inputs: complete runner result and an entirely new, nonhistorical directory.
# Output: paths to exact RDS, reviewable records/settings/data, audit and manifest.
# Null/not-run stages are omitted as files and are explicitly listed in statuses.
write_complete_trial_audit <- function(result, path) {
  n_s <- .validate_complete_audit_result(result)
  if (!requireNamespace("jsonlite", quietly = TRUE)) {
    stop("jsonlite is required to write a complete-trial audit packet.", call. = FALSE)
  }
  path <- .complete_audit_directory(path, must_be_new = TRUE)
  if (!dir.create(path, recursive = TRUE, showWarnings = FALSE)) {
    stop("Cannot create a fresh complete-trial output directory.", call. = FALSE)
  }
  files <- character()
  register <- function(name) {
    file <- file.path(path, name)
    files[[name]] <<- file
    file
  }
  json <- function(x, name) {
    jsonlite::write_json(.complete_audit_json_safe(x), register(name),
                         pretty = TRUE, auto_unbox = TRUE,
                         na = "null", null = "null", digits = 16)
  }
  csv <- function(x, name) {
    if (!is.data.frame(x)) stop("CSV audit data must be a data frame: ", name, call. = FALSE)
    utils::write.csv(x, register(name), row.names = FALSE, na = "")
  }
  rds <- function(x, name) saveRDS(x, register(name), version = 3L)
  optional_frame <- function(x, name) if (!is.null(x)) csv(x, name)
  record <- result$record
  json(record, "record.json")
  flat_record <- lapply(record, function(value) {
    if (is.atomic(value) && length(value) == 1L) return(as.character(value))
    as.character(jsonlite::toJSON(.complete_audit_json_safe(value), auto_unbox = TRUE,
                                  na = "null", null = "null", digits = 16))
  })
  csv(as.data.frame(flat_record, stringsAsFactors = FALSE, optional = TRUE), "record.csv")
  json(result$design_spec, "design_spec.json")
  json(result$scenario_spec, "scenario_spec.json")
  json(result$run_spec, "run_spec.json")
  json(result$streams, "rng_streams.json")
  json(result$audit$events, "audit_events.json")
  json(result$gate, "stage1_gate.json")
  csv(result$data$stage1, "stage1_joint.csv")
  optional_frame(result$data[["historical"]], "historical_baselines.csv")
  optional_frame(result$data[["trial_candidates"]], "trial_candidate_baselines.csv")
  if (!is.null(result$target_rule)) {
    rds(result$target_rule, "target_rule.rds")
    optional_frame(result$target_rule[["mapping"]], "target_mapping.csv")
    if (!is.null(result$target_rule[["path_results"]])) {
      json(result$target_rule[["path_results"]], "target_search_traces.json")
    }
  }
  if (!is.null(result$target)) json(result$target, "target_lookup.json")
  if (!is.null(result$plan)) {
    json(result$plan[setdiff(names(result$plan), c("fit", "draws", "draw_ids"))],
         "planning_summary.json")
    optional_frame(result$plan$draws, "planning_draws.csv")
    if (!is.null(result$plan$draw_ids)) json(result$plan$draw_ids, "planning_draw_ids.json")
  }
  if (!is.null(result$implementation)) {
    json(result$implementation$allocation, "allocation.json")
    operation <- result$implementation$operation
    operation[["fit"]] <- NULL
    json(operation, "operational_review.json")
    csv(data.frame(id = result$implementation$locked_ec$id), "locked_ec_ids.csv")
    optional_frame(result$implementation$locked_ec, "locked_ec_baselines.csv")
  }
  if (!is.null(result$outcomes)) {
    optional_frame(result$outcomes$trial, "trial_completed.csv")
    optional_frame(result$outcomes$historical, "historical_completed.csv")
  }
  if (!is.null(result$analysis)) {
    analysis <- result$analysis
    omit <- c("fit", "hybrid_attempt", "weights", "bootstrap", "bootstrap_indices", "balance")
    json(analysis[setdiff(names(analysis), omit)], "final_analysis_summary.json")
    optional_frame(analysis$weights, "final_weights.csv")
    optional_frame(analysis$bootstrap, "bootstrap_draws.csv")
    optional_frame(analysis$balance, "final_balance.csv")
    if (!is.null(analysis$bootstrap_indices)) json(analysis$bootstrap_indices, "bootstrap_indices.json")
  }
  stages <- c("target_lookup", "ec_planning", "stage2_implementation", "outcomes", "final_analysis")
  values <- list(result$target, result$plan, result$implementation, result$outcomes, result$analysis)
  statuses <- data.frame(stage = stages,
    status = ifelse(vapply(values, is.null, logical(1)), "not_run", "available"),
    trial_path = record$path, stringsAsFactors = FALSE)
  csv(statuses, "stage_status.csv")
  json(statuses, "stage_status.json")
  timings <- result$timings
  csv(data.frame(stage = if (is.null(names(timings))) character(length(timings)) else names(timings),
                 elapsed_sec = as.numeric(timings), stringsAsFactors = FALSE), "stage_timings.csv")
  rds(result, "replicate.rds")
  writeLines(capture.output(sessionInfo()), register("session_info.txt"))
  packages <- c("jsonlite", "brglm2", "detectseparation")
  available <- vapply(packages, requireNamespace, logical(1), quietly = TRUE)
  versions <- vapply(seq_along(packages), function(i) {
    if (available[i]) as.character(utils::packageVersion(packages[i])) else NA_character_
  }, character(1))
  csv(data.frame(package = packages, available = available, version = versions),
      "dependency_versions.csv")
  sources <- sort(list.files("R", pattern = "\\.R$", full.names = TRUE, recursive = TRUE))
  csv(data.frame(path = sources, md5 = unname(tools::md5sum(sources)),
                 stringsAsFactors = FALSE), "source_checksums.csv")
  git_value <- function(arguments) {
    tryCatch({
      output <- suppressWarnings(system2("git", arguments, stdout = TRUE, stderr = TRUE))
      list(available = is.null(attr(output, "status")), output = unname(output))
    }, error = function(e) list(available = FALSE, reason = conditionMessage(e)))
  }
  json(list(head = git_value(c("rev-parse", "HEAD")),
            worktree_status = git_value(c("status", "--porcelain"))), "source_git.json")
  writeLines(c(
    "# Single complete-trial debug audit",
    "",
    paste0("Path: ", record$path, "; run_status: completed; decision_status: known."),
    paste0("Stage 1: n_s=", n_s, ", x=", record$x,
           "; selected M=", if (is.na(record$M)) "not selected" else record$M,
           "; total new enrollment=", record$n_new, "."),
    "",
    "This is one complete-trial debug record, not calibration, validation, power or coverage evidence.",
    "Stage 1 X/Y/response probabilities and all completed stage data are saved exactly as supplied.",
    "The writer does not generate outcomes, repair missing values, select targets or change decisions.",
    "Unit-test fixtures, when present, are labeled in run_spec/record; they are not generative-trial evidence.",
    "Not-run Stage 2 inference and ESS remain NA/null; absent stage files are listed in stage_status.json.",
    "Counts of zero actual enrollment do not imply measured zero ESS.",
    "",
    "Read record.json and stage_status.json first. replicate.rds is the exact replay snapshot.",
    "target_rule.rds retains the entire planning mapping and traces, not a calibration certificate.",
    "rng_streams.json, settings and source checksums support same-sample replay.",
    "audit_events.json preserves ordered decisions, review provenance and numerical recovery.",
    "A known no-positive decision with no valid inference is not a valid non-rejection.",
    "Execution errors are saved separately and are never assigned a statistical outcome here.",
    "artifact_manifest.csv is generated last and intentionally excludes itself."
  ), register("README.md"))
  manifest_files <- sort(list.files(path, full.names = TRUE))
  manifest_files <- manifest_files[basename(manifest_files) != "artifact_manifest.csv"]
  csv(data.frame(file = basename(manifest_files), bytes = file.info(manifest_files)$size,
                 md5 = unname(tools::md5sum(manifest_files)), stringsAsFactors = FALSE),
      "artifact_manifest.csv")
  invisible(list(path = path, record = file.path(path, "record.json"),
    summary = file.path(path, "record.json"), audit = file.path(path, "audit_events.json"),
    replicate = file.path(path, "replicate.rds"), manifest = file.path(path, "artifact_manifest.csv"),
    stage_status = file.path(path, "stage_status.json"), files = files))
}

# Purpose: persist an execution-error checkpoint for replay of the same sample.
# Inputs: original condition, completed context, settings/rule/streams/audit and
# stage timings; failure_dir may contain previous uniquely named error packets.
# Output: new recovery-RDS path, or NULL with an additional diagnostic if saving
# itself fails. The caller must rethrow the ORIGINAL error; no phi is assigned.
save_complete_trial_failure <- function(error, context, design_spec, scenario_spec,
                                        run_spec, target_rule, streams, audit,
                                        timings, failure_dir) {
  saved_path <- NULL
  tryCatch({
    directory <- .complete_audit_directory(failure_dir, must_be_new = FALSE)
    if (!dir.exists(directory) && !dir.create(directory, recursive = TRUE, showWarnings = FALSE)) {
      stop("Cannot create complete-trial failure directory.")
    }
    seed <- if (is.list(run_spec)) run_spec[["seed"]] else NULL
    seed_label <- if (is.numeric(seed) && length(seed) == 1L && is.finite(seed)) {
      format(seed, scientific = FALSE, trim = TRUE)
    } else "unknown"
    destination <- tempfile(paste0("complete_trial_error_seed_", seed_label, "_"),
                            tmpdir = directory, fileext = ".rds")
    error_info <- if (inherits(error, "condition")) {
      list(class = class(error), message = conditionMessage(error),
           call = if (is.null(conditionCall(error))) NULL else
             paste(deparse(conditionCall(error)), collapse = "\n"))
    } else list(class = class(error), message = "Original error was not a condition object.")
    payload <- list(run_type = "single_complete_trial_debug", run_status = "execution_error",
                    decision_status = "not_assigned_execution_error",
                    design_spec = design_spec, scenario_spec = scenario_spec,
                    run_spec = run_spec, target_rule = target_rule, streams = streams,
                    completed_context = if (is.environment(context)) as.list(context) else context,
                    error = error_info, original_condition = error, audit = audit,
                    timings = timings, session = sessionInfo(),
                    recovery = "Repair the engineering error and replay this same seed/sample; do not replace it.")
    saveRDS(payload, destination, version = 3L)
    saved_path <- destination
    invisible(destination)
  }, error = function(save_error) {
    # Never overwrite the condition handled by the runner's outer tryCatch.
    original <- if (inherits(error, "condition")) conditionMessage(error) else "unknown original error"
    message("Could not save complete-trial recovery snapshot: ", conditionMessage(save_error),
            ". Original execution error remains: ", original)
    invisible(NULL)
  })
}
