# Aim 1 RCC orchestration only: no new statistical methods or formal qualification.
# Inputs: passing frozen validation + declared execution plan. Outputs: paired
# packet records, durable per-batch progress and existing Tables 3--7 exporters.

.aim1_rcc_path <- function(path) {
  if (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path)) stop("Supply one path.")
  path <- path.expand(path)
  if (!startsWith(path, "/")) path <- file.path(getwd(), path)
  sub("/+$", "", path)
}
.aim1_rcc_ns <- function() {
  if (!requireNamespace("tsahec", quietly = TRUE)) stop("Install the accepted tsahec package first.")
  asNamespace("tsahec")
}
.aim1_rcc_fun <- function(engine, name) get(name, envir = engine, inherits = TRUE)
.aim1_rcc_sig <- function(value) .aim1_rcc_ns()$.target_rule_md5(value)
.aim1_rcc_save <- function(value, path) .aim1_rcc_ns()$.aim1_write_rds(value, path)
.aim1_rcc_csv <- function(value, path) .aim1_rcc_ns()$.batch4_csv(value, path)
.aim1_rcc_json <- function(value, path) .aim1_rcc_ns()$.aim1_json(value, path)
.aim1_rcc_fingerprints <- function(paths) .aim1_rcc_ns()$.aim1_fingerprints(paths)
.aim1_rcc_prior_inputs <- function(config, engine, reserved = character()) {
  registered <- .aim1_rcc_fun(engine, ".aim1_rcc_prior_files")
  unique(c(config$prior_rng_schedule_files, registered, reserved))
}
.aim1_rcc_sources <- function() {
  paths <- file.path(.aim1_rcc_root, c("user/aim1_rcc.R", "R/simulation/aim1_rcc.R",
    "R/simulation/aim1_rcc_engine.R", "scripts/server_aim1/current/aim1_config.R",
    "scripts/server_aim1/current/run_aim1.R", "scripts/server_aim1/current/run_aim1.sbatch",
    "scripts/server_aim1/current/collect_aim1.sbatch"))
  normalizePath(paths, mustWork = TRUE)
}

# Pure configuration and preview; neither allocates streams nor generates data.
aim1_rcc_config <- function(validation_review_dir, output_dir, master_seed,
    prior_rng_schedule_files = character(), n_S = 70L, x = 42L, n_H = 300L,
    M = 155L, R = 2000L, batch_size = 200L, B = 1000L, B_boot = 1000L) {
  values <- list(n_S = n_S, x = x, n_H = n_H, M = M, R = R,
    batch_size = batch_size, B = B, B_boot = B_boot, master_seed = master_seed)
  if (any(!vapply(values, function(z) is.numeric(z) && length(z) == 1L &&
      !is.na(z) && is.finite(z) && z == floor(z) && z > 0 && z < .Machine$integer.max, logical(1)))) {
    stop("Use positive integer dimensions, budgets and an explicit seed.")
  }
  values <- lapply(values, as.integer)
  expected <- values[c("n_S", "x", "n_H", "M", "B", "B_boot")]
  if (!identical(expected, list(n_S = 70L, x = 42L, n_H = 300L, M = 155L, B = 1000L, B_boot = 1000L)) ||
      values$R != 2000L || values$batch_size != 200L) {
    stop("This declared RCC plan requires 70/42/300/155, R=2000, batch_size=200 and B=B_boot=1000.")
  }
  if (!is.character(prior_rng_schedule_files) || anyNA(prior_rng_schedule_files) ||
      anyDuplicated(prior_rng_schedule_files)) stop("Supply unique applicable prior schedule paths.")
  review <- .aim1_rcc_path(validation_review_dir)
  list(schema = "tsahec_aim1_rcc_config_v1", validation_review_dir = review,
    validation_dir = file.path(review, "workflow"), output_dir = .aim1_rcc_path(output_dir),
    master_seed = values$master_seed,
    plan_seeds = list(primary = values$master_seed, shift = values$master_seed + 1L),
    expected = expected, R = values$R, batch_size = values$batch_size,
    prior_rng_schedule_files = vapply(prior_rng_schedule_files, .aim1_rcc_path, character(1), USE.NAMES = FALSE),
    save_policy = "lightweight_success_full_error_context")
}
.aim1_rcc_check_config <- function(config) {
  if (!is.list(config) || anyDuplicated(names(config)) ||
      !identical(config$schema, "tsahec_aim1_rcc_config_v1")) stop("Unknown Aim 1 RCC configuration.")
  rebuilt <- do.call(aim1_rcc_config, c(config[c("validation_review_dir", "output_dir", "master_seed",
    "prior_rng_schedule_files", "R", "batch_size")], config$expected))
  if (!identical(config, rebuilt)) stop("Aim 1 RCC configuration changed or has unsupported fields.")
  config
}
aim1_rcc_preview <- function(config) {
  config <- .aim1_rcc_check_config(config)
  cells <- data.frame(plan_key = c(rep("primary", 6L), rep("shift", 2L)),
    setting_id = c(rep(c("high", "moderate", "low"), each = 2L), rep("mild_baseline_shift", 2L)),
    scenario_id = rep(c("H0", "H1"), 4L), lambda = c(rep(c(.80, .50, .20), each = 2L), .50, .50))
  result <- do.call(rbind, lapply(seq_len(nrow(cells)), function(i) {
    z <- cells[rep(i, 10L), , drop = FALSE]
    z$batch_id <- (i - 1L) * 10L + seq_len(10L)
    z$replicate_start <- (seq_len(10L) - 1L) * config$batch_size + 1L
    z$replicate_end <- seq_len(10L) * config$batch_size
    z$packets <- config$batch_size
    z$methods <- if (i <= 6L) "support|matching|planning_only|rct_only" else "support|planning_only"
    z$method_executions <- config$batch_size * if (i <= 6L) 4L else 2L
    z
  }))
  rownames(result) <- NULL
  result[c("batch_id", setdiff(names(result), "batch_id"))]
}

.aim1_rcc_task_metadata <- function(plan) {
  tasks <- plan$tasks
  if (!"conduct_id" %in% names(tasks)) tasks$conduct_id <- NA_character_
  tasks$lambda <- vapply(plan$spec$settings[tasks$setting_id], `[[`, numeric(1), "lambda")
  tasks$baseline_profile <- vapply(plan$spec$settings[tasks$setting_id], `[[`, character(1), "baseline_profile")
  tasks$sensitivity <- if (is.null(plan$spec[["sensitivity"]])) NA_character_ else plan$spec$sensitivity
  for (name in c("n_S", "x", "M", "n_H", "B", "B_boot", "alpha_star", "manuscript_commit", "M_source")) {
    tasks[[name]] <- plan$spec[[name]]
  }
  for (name in c("test_only", "calibration_status", "validation_status")) tasks[[name]] <- plan[[name]]
  for (name in c("calibration_id", "validation_id", "frozen_design_id", "rule_id")) {
    tasks[[name]] <- if (is.null(plan$validation_handoff[[name]])) NA_character_ else plan$validation_handoff[[name]]
  }
  tasks$expected_methods <- paste(plan$spec$methods, collapse = "|")
  tasks$status <- "not_started"
  tasks
}
.aim1_rcc_assignments <- function(plans, preview) {
  result <- lapply(names(plans), function(key) {
    tasks <- .aim1_rcc_task_metadata(plans[[key]])
    tasks$plan_key <- key
    tasks$batch_id <- vapply(seq_len(nrow(tasks)), function(i) {
      rows <- preview$plan_key == key & preview$setting_id == tasks$setting_id[i] &
        preview$scenario_id == tasks$scenario_id[i] & tasks$replicate_id[i] >= preview$replicate_start &
        tasks$replicate_id[i] <= preview$replicate_end
      if (sum(rows) != 1L) stop("A packet does not have exactly one frozen batch.")
      preview$batch_id[rows]
    }, integer(1))
    tasks
  })
  result <- do.call(rbind, result); rownames(result) <- NULL
  if (nrow(result) != 16000L || anyDuplicated(result$packet_id) || anyDuplicated(result$task_id) ||
      !identical(as.integer(table(factor(result$batch_id, levels = 1:80))), rep(200L, 80L))) {
    stop("Incomplete, duplicate or overlapping Aim 1 batch assignment.")
  }
  result
}

# A real passing validation authority is consulted before output/RNG preparation.
prepare_aim1_rcc <- function(config) {
  config <- .aim1_rcc_check_config(config)
  root <- config$output_dir
  if (file.exists(root)) stop("Preserve the existing output; use its run/resume commands.")
  sources <- .aim1_rcc_sources()
  engine <- .aim1_rcc_load_engine(config, sources)
  if (!dir.create(root, recursive = TRUE)) stop("Cannot create Aim 1 output directory.")
  dir.create(file.path(root, "plans"))
  .aim1_rcc_json(config, file.path(root, "configuration.json"))
  plans <- list(); reserved <- character()
  tryCatch({
    for (key in c("primary", "shift")) {
      input <- list(validation_dir = config$validation_dir, output_dir = file.path(root, "packets", key),
        master_seed = config$plan_seeds[[key]], R = config$R, scenario_ids = c("H0", "H1"),
        prior_rng_schedule_files = .aim1_rcc_prior_inputs(config, engine, reserved), M_source = "validated_aim2")
      if (key == "shift") input$sensitivity <- "mild_baseline_shift"
      plan <- .aim1_rcc_fun(engine, "prepare_aim1_plan")(input)
      .aim1_rcc_fun(engine, "validate_aim1_plan")(plan)
      if (isTRUE(plan$test_only) || plan$spec$M != config$expected$M || plan$validation_status != "passing") {
        stop("Prepared plan differs from the qualified fixed input.")
      }
      plans[[key]] <- plan
      .aim1_rcc_save(plan, file.path(root, "plans", paste0(key, ".rds")))
      schedule <- file.path(root, "plans", paste0(key, "_rng_schedule.csv"))
      .aim1_rcc_csv(plan$rng_schedule, schedule)
      reserved <- c(reserved, schedule)
    }
    rng <- do.call(rbind, lapply(names(plans), function(key) {
      z <- plans[[key]]$rng_schedule; z$plan_key <- key; z
    }))
    rownames(rng) <- NULL
    if (anyDuplicated(rng$rng_state)) stop("Primary and shifted plans overlap in RNG states.")
    preview <- aim1_rcc_preview(config)
    assignments <- .aim1_rcc_assignments(plans, preview)
    .aim1_rcc_csv(preview, file.path(root, "batch_schedule.csv"))
    .aim1_rcc_csv(assignments, file.path(root, "requested_tasks.csv"))
    .aim1_rcc_csv(rng, file.path(root, "rng_schedule.csv"))
    .aim1_rcc_json(config, file.path(root, "configuration.json"))
    plan_paths <- file.path(root, "plans", paste0(c("primary", "shift"), ".rds"))
    frozen <- list(schema = "tsahec_aim1_rcc_study_v1", config = config,
      plan_files = .aim1_rcc_fingerprints(plan_paths),
      files = .aim1_rcc_fingerprints(file.path(root, c("batch_schedule.csv", "requested_tasks.csv",
        "rng_schedule.csv", "configuration.json", "plans/primary_rng_schedule.csv", "plans/shift_rng_schedule.csv"))),
      source = .aim1_rcc_fingerprints(sources), runtime = .aim1_rcc_ns()$.aim1_runtime())
    frozen$signature <- .aim1_rcc_sig(frozen)
    .aim1_rcc_save(frozen, file.path(root, "frozen.rds"))
    .aim1_rcc_json(list(status = "prepared_not_started", packets = 16000L, batches = 80L,
      method_executions_requested = 56000L, component_states = nrow(rng),
      formal_aim1_packets_executed = 0L, statistical_rule = "validated_Aim2_M42",
      study_signature = frozen$signature), file.path(root, "preparation.json"))
    message("Prepared 80 batches / 16000 packets / 56000 method executions; executed: 0.")
    root
  }, error = function(error) {
    .aim1_rcc_save(list(message = conditionMessage(error), completed_plan_keys = names(plans),
      reserved_schedules = reserved, config = config, patients_generated = 0L), file.path(root, "prepare_failure.rds"))
    stop(error)
  })
}
.aim1_rcc_read <- function(output_dir) {
  root <- normalizePath(output_dir, mustWork = TRUE)
  frozen <- readRDS(file.path(root, "frozen.rds"))
  if (!identical(frozen$schema, "tsahec_aim1_rcc_study_v1") ||
      !identical(frozen$signature, .aim1_rcc_sig(frozen[setdiff(names(frozen), "signature")]))) stop("Frozen RCC study changed.")
  .aim1_rcc_check_config(frozen$config)
  if (!identical(root, frozen$config$output_dir) ||
      !identical(frozen$source, .aim1_rcc_fingerprints(.aim1_rcc_sources())) ||
      !identical(frozen$files, .aim1_rcc_fingerprints(frozen$files$path)) ||
      !identical(frozen$plan_files, .aim1_rcc_fingerprints(frozen$plan_files$path)) ||
      !identical(frozen$runtime, .aim1_rcc_ns()$.aim1_runtime())) stop("RCC configuration, sources, plan or runtime drift.")
  tasks <- utils::read.csv(file.path(root, "requested_tasks.csv"), stringsAsFactors = FALSE, na.strings = c("", "NA"))
  schedule <- utils::read.csv(file.path(root, "batch_schedule.csv"), stringsAsFactors = FALSE)
  if (nrow(tasks) != 16000L || nrow(schedule) != 80L || anyDuplicated(tasks$packet_id) ||
      !identical(as.integer(table(factor(tasks$batch_id, levels = 1:80))), rep(200L, 80L)) ||
      !isTRUE(all.equal(schedule, aim1_rcc_preview(frozen$config), check.attributes = FALSE))) stop("RCC task schedule changed.")
  list(root = root, frozen = frozen, tasks = tasks, schedule = schedule)
}
.aim1_rcc_lock <- function(path, code) {
  if (!dir.create(path, showWarnings = FALSE)) stop("Execution lock exists; inspect its Slurm owner: ", path)
  on.exit(unlink(path, recursive = TRUE), add = TRUE)
  writeLines(c(paste("job", Sys.getenv("SLURM_JOB_ID")), paste("host", Sys.info()[["nodename"]]),
    paste("pid", Sys.getpid()), paste("started", Sys.time())), file.path(path, "owner.txt"))
  force(code)
}
.aim1_rcc_packet_path <- function(plan, task) file.path(plan$spec$output_dir, task$task_id)
.aim1_rcc_read_completion <- function(path, plan, task, study_signature) {
  file <- file.path(path, "completion.rds")
  if (file.exists(file.path(path, "failure.rds"))) stop("A failed packet is preserved; inspect before any retry: ", path)
  if (!file.exists(file)) return(NULL)
  saved <- readRDS(file); rows <- saved$method_records
  if (!identical(saved$schema, "tsahec_aim1_rcc_packet_v1") || !identical(saved$status, "completed") ||
      !identical(saved$signature, .aim1_rcc_sig(saved[setdiff(names(saved), "signature")])) ||
      !identical(saved$study_signature, study_signature) || !identical(saved$plan_signature, plan$signature) ||
      !identical(saved$task_id, task$task_id) || !identical(saved$packet_id, task$packet_id) ||
      !identical(saved$component_states, plan$streams[[task$task_id]]) ||
      !is.data.frame(rows) || !identical(as.character(rows$method), plan$spec$methods) ||
      !all(rows$task_id == task$task_id & rows$packet_id == task$packet_id & rows$plan_id == plan$plan_id) ||
      !all(rows$scenario_id == task$scenario_id & rows$setting_id == task$setting_id &
        rows$replicate_id == task$replicate_id & rows$B == plan$spec$B & rows$B_boot == plan$spec$B_boot &
        rows$M_source == plan$M_source & rows$calibration_status == plan$calibration_status &
        rows$validation_status == plan$validation_status) ||
      !all(rows$execution_status == "completed") || !identical(rows$test_only, rep(plan$test_only, nrow(rows))) ||
      !all(rows$M == plan$spec$M & rows$n_S == plan$spec$n_S & rows$x == plan$spec$x & rows$n_H == plan$spec$n_H)) {
    stop("Invalid or mixed-plan Aim 1 completion receipt: ", file)
  }
  rows
}

# Same scientific call order as the existing paired replicate; success saves
# scalar records/check identities only. Failure retains the complete context.
.aim1_rcc_compute_packet <- function(engine, plan, task, path, study_signature) {
  if (!dir.create(path, recursive = TRUE)) stop("Cannot create packet output: ", path)
  context <- new.env(parent = emptyenv()); context$results <- list()
  started <- proc.time()[["elapsed"]]; stage <- "shared_packet"; method <- NA_character_
  tryCatch({
    packet <- .aim1_rcc_fun(engine, ".aim1_build_packet")(plan, task); context$packet <- packet
    baseline <- .aim1_rcc_sig(packet$data)
    stage <- "outcome_blind_conduct"
    conduct <- .aim1_rcc_fun(engine, ".aim1_conduct_all")(packet, plan, task); context$conduct <- conduct
    if (!identical(baseline, .aim1_rcc_sig(packet$data))) stop("A method changed the baseline packet.")
    stage <- "paired_outcomes"
    packet$outcome_bank <- .aim1_rcc_fun(engine, "aim1_make_outcome_bank")(packet$data, task$truth,
      packet$config, packet$streams$shared); context$packet <- packet
    rows <- list(); identities <- list()
    for (method in plan$spec$methods) {
      stage <- "final_analysis"; method_start <- proc.time()[["elapsed"]]
      streams <- c(packet$streams$shared, packet$streams$methods[[method]])
      value <- .aim1_rcc_fun(engine, ".aim1_execute_method")(plan, task, method, packet,
        conduct$implementations[[method]], streams, conduct$audits[[method]])
      context$results[[method]] <- value
      elapsed <- proc.time()[["elapsed"]] - method_start + conduct$timings[[method]]
      rows[[method]] <- .aim1_rcc_fun(engine, "aim1_method_record")(plan, task, method, packet$config,
        value, elapsed, audit_path = file.path(path, "completion.rds"))
      identities[[method]] <- list(locked_ids = .aim1_rcc_sig(value$analysis$locked_ids),
        allocation = .aim1_rcc_sig(value$implementation$allocation),
        outcomes = .aim1_rcc_sig(value$outcomes$pairing))
    }
    records <- do.call(rbind, rows); rownames(records) <- NULL
    saved <- list(schema = "tsahec_aim1_rcc_packet_v1", status = "completed", study_signature = study_signature,
      plan_signature = plan$signature, task_id = task$task_id, packet_id = task$packet_id,
      method_records = records, component_states = plan$streams[[task$task_id]],
      identities = identities, baseline_signature = baseline, outcome_bank_signature = packet$outcome_bank$signature,
      elapsed_seconds = proc.time()[["elapsed"]] - started)
    saved$signature <- .aim1_rcc_sig(saved)
    .aim1_rcc_save(saved, file.path(path, "completion.rds"))
    records
  }, error = function(error) {
    .aim1_rcc_save(list(schema = "tsahec_aim1_rcc_failure_v1", status = "execution_error",
      study_signature = study_signature, plan_signature = plan$signature, task = task,
      stage = stage, method = method, condition_class = class(error), message = conditionMessage(error),
      context = as.list(context), build_partial = error$aim1_partial_packet,
      component_states = plan$streams[[task$task_id]], statistical_decision_assigned = FALSE), file.path(path, "failure.rds"))
    stop(error)
  })
}

run_aim1_rcc_batch <- function(output_dir, batch_id) {
  study <- .aim1_rcc_read(output_dir)
  if (!is.numeric(batch_id) || length(batch_id) != 1L || is.na(batch_id) || !batch_id %in% 1:80) stop("Use batch_id 1:80.")
  tasks <- study$tasks[study$tasks$batch_id == batch_id, , drop = FALSE]
  directory <- file.path(study$root, "batches", sprintf("batch_%03d", batch_id))
  dir.create(directory, recursive = TRUE, showWarnings = FALSE)
  .aim1_rcc_lock(file.path(directory, "execution.lock"), {
    engine <- .aim1_rcc_load_engine(study$frozen$config, .aim1_rcc_sources())
    key <- unique(tasks$plan_key); stopifnot(length(key) == 1L)
    plan <- readRDS(study$frozen$plan_files$path[match(key, c("primary", "shift"))])
    .aim1_rcc_fun(engine, "validate_aim1_plan")(plan)
    tasks$status <- "not_started"; tasks$error <- NA_character_
    started <- proc.time()[["elapsed"]]; completed_before <- 0L; final_verified <- FALSE
    save_progress <- function() {
      .aim1_rcc_save(list(batch_id = as.integer(batch_id), study_signature = study$frozen$signature,
        tasks = tasks, elapsed_seconds = proc.time()[["elapsed"]] - started,
        completed_before = completed_before, final_verified = final_verified,
        updated_utc = format(Sys.time(), tz = "UTC", usetz = TRUE)),
        file.path(directory, "progress.rds"))
    }
    for (i in seq_len(nrow(tasks))) {
      task <- .aim1_rcc_fun(engine, ".aim1_task")(plan, tasks$setting_id[i], tasks$scenario_id[i], tasks$replicate_id[i])
      path <- .aim1_rcc_packet_path(plan, task)
      rows <- .aim1_rcc_read_completion(path, plan, task, study$frozen$signature)
      if (!is.null(rows)) { tasks$status[i] <- "completed"; completed_before <- completed_before + 1L }
    }
    save_progress()
    for (i in which(tasks$status != "completed")) {
      task <- .aim1_rcc_fun(engine, ".aim1_task")(plan, tasks$setting_id[i], tasks$scenario_id[i], tasks$replicate_id[i])
      path <- .aim1_rcc_packet_path(plan, task)
      if (dir.exists(path)) {
        interrupted <- paste0(path, ".interrupted-", format(Sys.time(), "%Y%m%dT%H%M%S"), "-", Sys.getpid())
        if (!file.rename(path, interrupted)) stop("Cannot preserve interrupted packet.")
      }
      tasks$status[i] <- "running"; save_progress()
      tryCatch({
        .aim1_rcc_compute_packet(engine, plan, task, path, study$frozen$signature)
        .aim1_rcc_read_completion(path, plan, task, study$frozen$signature)
        tasks$status[i] <- "completed"; save_progress()
        cat(sprintf("Batch %d: %d/200 packets saved; %.1f seconds this invocation\n", batch_id,
          sum(tasks$status == "completed"), proc.time()[["elapsed"]] - started)); flush.console()
      }, error = function(error) {
        tasks$status[i] <- "execution_error"; tasks$error[i] <- conditionMessage(error); save_progress(); stop(error)
      })
    }
    .aim1_rcc_fun(engine, ".aim1_rcc_recheck")()
    .aim1_rcc_read(study$root)
    final_verified <- TRUE; save_progress()
    invisible(tasks)
  })
}

aim1_rcc_status <- function(output_dir) {
  study <- .aim1_rcc_read(output_dir)
  result <- lapply(1:80, function(id) {
    path <- file.path(study$root, "batches", sprintf("batch_%03d", id), "progress.rds")
    if (!file.exists(path)) return(data.frame(batch_id = id, completed = 0L, failed = 0L,
      remaining = 200L, elapsed_seconds = 0, checkpoint = "not_started"))
    p <- readRDS(path)
    wanted <- study$tasks[study$tasks$batch_id == id, , drop = FALSE]
    if (!identical(p$study_signature, study$frozen$signature) || !identical(p$tasks$task_id, wanted$task_id) ||
        any(!p$tasks$status %in% c("not_started", "running", "completed", "execution_error"))) stop("Changed batch progress receipt.")
    data.frame(batch_id = id, completed = sum(p$tasks$status == "completed"),
      failed = sum(p$tasks$status == "execution_error"), remaining = sum(p$tasks$status != "completed"),
      elapsed_seconds = p$elapsed_seconds, checkpoint = if (all(p$tasks$status == "completed") &&
        isTRUE(p$final_verified)) "completed" else "incomplete")
  })
  do.call(rbind, result)
}

collect_aim1_rcc <- function(output_dir) {
  study <- .aim1_rcc_read(output_dir)
  .aim1_rcc_lock(file.path(study$root, "collection.lock"), {
    engine <- .aim1_rcc_load_engine(study$frozen$config, .aim1_rcc_sources())
    plans <- setNames(lapply(study$frozen$plan_files$path, readRDS), c("primary", "shift"))
    for (plan in plans) .aim1_rcc_fun(engine, "validate_aim1_plan")(plan)
    tasks <- study$tasks; records <- vector("list", nrow(tasks))
    for (i in seq_len(nrow(tasks))) {
      plan <- plans[[tasks$plan_key[i]]]
      task <- .aim1_rcc_fun(engine, ".aim1_task")(plan, tasks$setting_id[i], tasks$scenario_id[i], tasks$replicate_id[i])
      packet_path <- .aim1_rcc_packet_path(plan, task)
      failed <- file.exists(file.path(packet_path, "failure.rds"))
      rows <- if (failed) NULL else .aim1_rcc_read_completion(packet_path, plan, task, study$frozen$signature)
      tasks$status[i] <- if (failed) "execution_error" else if (is.null(rows)) "not_started" else "completed"
      records[[i]] <- rows
    }
    .aim1_rcc_csv(tasks, file.path(study$root, "task_status.csv"))
    if (!all(tasks$status == "completed")) stop("Incomplete execution: full requested task status saved; no final tables exported.")
    rows <- do.call(rbind, records); rownames(rows) <- NULL
    if (nrow(rows) != 56000L || anyDuplicated(paste(rows$packet_id, rows$method))) stop("Missing or duplicate method rows.")
    target <- file.path(study$root, "tables")
    if (file.exists(target)) {
      receipt_path <- file.path(study$root, "collection.rds")
      if (!file.exists(receipt_path)) stop("Partial table output is preserved; inspect before collection recovery.")
      receipt <- readRDS(receipt_path)
      if (!identical(receipt$study_signature, study$frozen$signature) ||
          !identical(receipt$signature, .aim1_rcc_sig(receipt[setdiff(names(receipt), "signature")])) ||
          !identical(receipt$records_signature, .aim1_rcc_sig(rows)) ||
          !identical(receipt$files, .aim1_rcc_fingerprints(receipt$files$path))) stop("Saved collection changed.")
      message("Existing collection verified; no packets or tables rerun.")
      return(invisible(receipt))
    }
    .aim1_rcc_csv(rows, file.path(study$root, "method_records.csv"))
    tables <- .aim1_rcc_fun(engine, "export_aim1_tables")(rows, tasks, target)
    files <- c(file.path(study$root, c("method_records.csv", "task_status.csv")), list.files(target, full.names = TRUE))
    receipt <- list(schema = "tsahec_aim1_rcc_collection_v1", study_signature = study$frozen$signature,
      requested_packets = 16000L, completed_packets = nrow(tasks), method_rows = nrow(rows),
      records_signature = .aim1_rcc_sig(rows),
      files = .aim1_rcc_fingerprints(files))
    receipt$signature <- .aim1_rcc_sig(receipt)
    .aim1_rcc_save(receipt, file.path(study$root, "collection.rds"))
    message("Collected 16000 paired packets / 56000 method rows; Tables 3--7 saved.")
    invisible(list(method_records = rows, task_status = tasks, tables = tables))
  })
}
