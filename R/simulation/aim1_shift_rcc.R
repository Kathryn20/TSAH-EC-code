# Isolated fixed-input study: Stage 2 X5 means .25/.50, Support vs Planning-only.
# The accepted package and original calibration/validation authority stay intact.
.shift_keys <- c("x5_shift_025", "x5_shift_050")
.shift_delta <- setNames(c(.25, .50), .shift_keys)
.shift_sig <- function(x) .aim1_rcc_sig(x)
.shift_fp <- function(paths) .aim1_rcc_fingerprints(paths)
.shift_save <- function(x, path) .aim1_rcc_save(x, path)
.shift_csv <- function(x, path) .aim1_rcc_csv(x, path)
.shift_fun <- function(engine, name) get(name, engine, inherits = TRUE)
.shift_bind <- function(rows) {
  columns <- unique(unlist(lapply(rows, names), use.names = FALSE))
  rows <- lapply(rows, function(z) {
    for (name in setdiff(columns, names(z))) z[[name]] <- NA
    z[columns]
  })
  result <- do.call(rbind, rows); rownames(result) <- NULL; result
}
.shift_path <- function(path) {
  path <- .aim1_rcc_path(path)
  if (grepl("[\r\n]", path)) stop("Use paths without line breaks.")
  result <- "/"
  for (part in strsplit(path, "/", fixed = TRUE)[[1L]]) {
    if (!nzchar(part) || part == ".") next
    result <- if (part == "..") dirname(result) else file.path(result, part)
    if (file.exists(result)) result <- normalizePath(result, mustWork = TRUE)
  }
  result
}
.shift_sources <- function() {
  files <- file.path(.aim1_shift_root, c("user/aim1_shift_rcc.R",
    "R/simulation/aim1_rcc_engine.R", "R/simulation/aim1_rcc.R",
    "R/simulation/aim1_shift_rcc.R", "R/reporting/aim1_shift_tables.R"))
  files <- c(files, list.files(file.path(.aim1_shift_root, "scripts/server_aim1_shift"),
    pattern = "[.](R|sh|sbatch)$", full.names = TRUE))
  normalizePath(sort(unique(files)), mustWork = TRUE)
}

# Pure inputs and deterministic 40-batch preview. No streams are allocated here.
aim1_shift_rcc_config <- function(validation_review_dir, primary_results_dir,
    supplementary_results_dir, output_dir, seeds, prior_rng_schedule_files = character()) {
  if (!is.numeric(seeds) || length(seeds) != 2L || anyNA(seeds) ||
      is.null(names(seeds)) || anyDuplicated(names(seeds)) ||
      !setequal(names(seeds), .shift_keys) || anyDuplicated(seeds) ||
      any(!is.finite(seeds) | seeds < 1 | seeds != floor(seeds) | seeds >= .Machine$integer.max)) {
    stop("Supply two distinct prespecified integer seeds named x5_shift_025/x5_shift_050.")
  }
  if (!is.character(prior_rng_schedule_files) || anyNA(prior_rng_schedule_files) ||
      anyDuplicated(prior_rng_schedule_files)) stop("Supply unique additional prior schedule paths.")
  review <- .shift_path(validation_review_dir); primary <- .shift_path(primary_results_dir)
  supplementary <- .shift_path(supplementary_results_dir); output <- .shift_path(output_dir)
  if (any(vapply(c(review, primary, supplementary, .aim1_shift_root), function(p) {
    output == p || startsWith(output, paste0(p, "/"))
  }, logical(1)))) stop("Use an output directory separate from all frozen input/source directories.")
  list(schema = "tsahec_aim1_x5_shift_config_v1", validation_review_dir = review,
    validation_dir = file.path(review, "workflow"), primary_results_dir = primary,
    supplementary_results_dir = supplementary, output_dir = output,
    seeds = setNames(as.integer(seeds[.shift_keys]), .shift_keys),
    expected = list(n_S = 70L, x = 42L, n_H = 300L, M = 155L, B = 1000L, B_boot = 1000L),
    deltas = .shift_delta, R = 2000L, batch_size = 200L,
    prior_rng_schedule_files = vapply(prior_rng_schedule_files, .shift_path, character(1), USE.NAMES = FALSE),
    save_policy = "paired_light_success_full_error")
}
.shift_check_config <- function(config) {
  if (!is.list(config) || anyDuplicated(names(config)) ||
      !identical(config$schema, "tsahec_aim1_x5_shift_config_v1")) stop("Unknown X5-shift configuration.")
  keys <- c("validation_review_dir", "primary_results_dir", "supplementary_results_dir",
    "output_dir", "seeds", "prior_rng_schedule_files")
  if (!identical(config, do.call(aim1_shift_rcc_config, config[keys]))) stop("X5-shift configuration or budget changed.")
  config
}
aim1_shift_rcc_preview <- function(config) {
  .shift_check_config(config)
  result <- do.call(rbind, lapply(seq_along(.shift_keys), function(i) {
    do.call(rbind, lapply(seq_along(c("H0", "H1")), function(j) {
      data.frame(batch_id = (i - 1L) * 20L + (j - 1L) * 10L + 1:10,
        plan_key = .shift_keys[i], stage2_x5_mean = unname(.shift_delta[i]),
        scenario_id = c("H0", "H1")[j],
        replicate_first = seq.int(1L, 1801L, 200L), replicate_last = seq.int(200L, 2000L, 200L),
        packets = 200L, methods = "support|planning_only", method_executions = 400L,
        execution_status = "planning_only", stringsAsFactors = FALSE)
    }))
  }))
  rownames(result) <- NULL; result
}
.shift_assignments <- function(plans, preview) {
  if (!identical(names(plans), .shift_keys)) stop("Require the two shift plans in declared order.")
  rows <- lapply(.shift_keys, function(key) {
    tasks <- .aim1_rcc_task_metadata(plans[[key]])
    tasks$plan_key <- key; tasks$stage2_x5_mean <- unname(.shift_delta[[key]])
    tasks$batch_id <- vapply(seq_len(nrow(tasks)), function(i) {
      hit <- preview$plan_key == key & preview$scenario_id == tasks$scenario_id[i] &
        tasks$replicate_id[i] >= preview$replicate_first & tasks$replicate_id[i] <= preview$replicate_last
      if (sum(hit) != 1L) stop("Each X5-shift task needs exactly one batch.")
      preview$batch_id[hit]
    }, integer(1))
    tasks
  })
  result <- .shift_bind(rows); result <- result[order(result$batch_id, result$replicate_id), ]
  rownames(result) <- NULL
  if (nrow(result) != 8000L || anyDuplicated(result$task_id) || anyDuplicated(result$packet_id) ||
      !identical(as.integer(table(factor(result$batch_id, levels = 1:40))), rep(200L, 40L)) ||
      any(table(result$plan_key, result$scenario_id) != 2000L) || any(!is.na(result$conduct_id))) {
    stop("Missing, duplicate, cross-scenario-paired or overlapping X5-shift tasks.")
  }
  result
}

# Verify only immutable supplementary artifacts; its ongoing results may grow.
.shift_input_files <- function(config) {
  root <- config$primary_results_dir
  primary <- readRDS(file.path(root, "frozen.rds")); receipt <- readRDS(file.path(root, "collection.rds"))
  if (!identical(primary$schema, "tsahec_aim1_rcc_study_v1") ||
      !identical(primary$signature, .shift_sig(primary[setdiff(names(primary), "signature")])) ||
      !identical(receipt$signature, .shift_sig(receipt[setdiff(names(receipt), "signature")])) ||
      !identical(receipt$study_signature, primary$signature) ||
      !identical(primary$config$expected, config$expected) || primary$config$R != 2000L ||
      !identical(.shift_path(primary$config$validation_dir), config$validation_dir) ||
      receipt$requested_packets != 16000L || receipt$completed_packets != 16000L || receipt$method_rows != 56000L) {
    stop("Require the completed original primary Aim 1 collection.")
  }
  for (x in list(primary$source, primary$files, primary$plan_files, receipt$files)) {
    if (!identical(x, .shift_fp(x$path))) stop("Original primary inputs/results changed.")
  }
  sr <- config$supplementary_results_dir
  if (file.exists(file.path(sr, "prepare_failure.rds"))) stop("Supplementary preparation is incomplete.")
  supplement <- readRDS(file.path(sr, "frozen.rds"))
  prepared <- jsonlite::read_json(file.path(sr, "preparation.json"), simplifyVector = TRUE)
  if (!identical(supplement$schema, "tsahec_supplementary_study_v1") ||
      !identical(supplement$signature, .shift_sig(supplement[setdiff(names(supplement), "signature")])) ||
      !identical(supplement$config$expected, config$expected) ||
      supplement$config$R != 2000L || !identical(prepared$status, "prepared_not_started") ||
      !identical(.shift_path(supplement$config$validation_dir), config$validation_dir) ||
      !identical(.shift_path(supplement$config$primary_results_dir), root) ||
      !identical(prepared$study_signature, supplement$signature) ||
      prepared$batches != 120L || prepared$scenario_analyses != 28000L || prepared$component_states != 256000L) {
    stop("Require the unchanged frozen 120-batch supplementary preparation.")
  }
  for (x in list(supplement$source, supplement$files, supplement$plan_files, supplement$inputs)) {
    if (!identical(x, .shift_fp(x$path))) stop("Original supplementary frozen inputs changed.")
  }
  rng <- utils::read.csv(file.path(sr, "rng_schedule.csv"), stringsAsFactors = FALSE, na.strings = c("", "NA"))
  if (nrow(rng) != 256000L || anyNA(rng$rng_state) || anyDuplicated(rng$rng_state)) {
    stop("Require all 256000 supplementary RNG reservations, including unexecuted tasks.")
  }
  unique(c(file.path(root, c("frozen.rds", "collection.rds", "configuration.json",
    "method_records.csv", "task_status.csv", "rng_schedule.csv")),
    file.path(sr, c("frozen.rds", "preparation.json", "configuration.json", "rng_schedule.csv")),
    primary$config$prior_rng_schedule_files, supplement$inputs$path,
    supplement$files$path, supplement$plan_files$path))
}
.shift_priors <- function(config, engine, reserved = character()) {
  primary <- readRDS(file.path(config$primary_results_dir, "frozen.rds"))
  supplementary <- readRDS(file.path(config$supplementary_results_dir, "frozen.rds"))
  paths <- unique(c(config$prior_rng_schedule_files,
    .shift_fun(engine, ".aim1_rcc_prior_files"), primary$config$prior_rng_schedule_files,
    supplementary$config$prior_rng_schedule_files,
    list.files(config$primary_results_dir, pattern = "rng_schedule[.]csv$", recursive = TRUE, full.names = TRUE),
    file.path(config$supplementary_results_dir, "rng_schedule.csv"),
    file.path(.aim1_shift_root, "provenance/local_test_rng_schedule.csv"), reserved))
  if (any(!file.exists(paths))) stop("An inherited/current/additional RNG reservation file is missing.")
  unique(normalizePath(paths, mustWork = TRUE))
}

# Extend closures in a child environment; never edit the installed namespace or
# any accepted source file. The packet-builder change is one guarded condition.
.shift_compose_engine <- function(base) {
  scope <- new.env(parent = base)
  scope$.shift_keys <- .shift_keys; scope$.shift_delta <- .shift_delta
  scope$.shift_original_settings <- .shift_fun(base, "aim1_sensitivity_settings")
  scope$.shift_original_profile <- .shift_fun(base, ".aim1_sensitivity_profile")
  scope$.shift_original_truth <- .shift_fun(base, ".aim1_apply_sensitivity_truth")
  bind <- function(name, fun) { environment(fun) <- scope; assign(name, fun, scope) }
  bind("aim1_sensitivity_settings", function() {
    result <- .shift_original_settings()
    for (key in .shift_keys) result[[key]] <- list(stage2_x5_mean = .shift_delta[[key]],
      baseline_profile = "mild_baseline_shift", methods = c("support", "planning_only"))
    result
  })
  bind(".aim1_sensitivity_profile", function(sensitivity) {
    if (!isTRUE(sensitivity %in% .shift_keys)) return(.shift_original_profile(sensitivity))
    result <- .shift_original_profile("mild_baseline_shift")
    result$stage2_x5_mean <- unname(.shift_delta[[sensitivity]])
    result
  })
  bind(".aim1_apply_sensitivity_truth", function(truth, sensitivity) {
    if (!isTRUE(sensitivity %in% .shift_keys)) return(.shift_original_truth(truth, sensitivity))
    offset <- truth$beta_X[[5L]] * .aim1_sensitivity_profile(sensitivity)$stage2_x5_mean
    truth$stage2_p_c <- prototype_trial_marginal_risk(truth$beta0 + offset, truth$beta_X)
    truth$stage2_p_e <- prototype_trial_marginal_risk(truth$beta0 + truth$betaT + offset, truth$beta_X)
    truth$stage2_ate <- truth$stage2_p_e - truth$stage2_p_c
    truth
  })
  for (name in c(".aim1_spec", ".aim1_validated_spec", ".aim1_apply_sensitivity_config",
      ".aim1_config", "prepare_aim1_plan", "validate_aim1_plan", "run_aim1_replicate")) {
    bind(name, .shift_fun(base, name))
  }
  packet <- .shift_fun(base, ".aim1_build_packet")
  old <- quote(identical(sensitivity, "mild_baseline_shift"))
  replacement <- quote(sensitivity %in% c("mild_baseline_shift", .shift_keys))
  changes <- 0L
  visit <- function(x) {
    if (!is.call(x)) return(x)
    if (identical(x, old)) { changes <<- changes + 1L; return(replacement) }
    as.call(lapply(as.list(x), visit))
  }
  body(packet) <- visit(body(packet))
  if (changes != 1L) stop("Accepted packet-builder shift guard changed; inspect before adapting.")
  bind(".aim1_build_packet", packet)
  lockEnvironment(scope, bindings = TRUE)
  scope
}
.shift_engine <- function(config) {
  .shift_input_files(config)
  .shift_compose_engine(.aim1_rcc_load_engine(config, .shift_sources()))
}

prepare_aim1_shift_rcc <- function(config) {
  config <- .shift_check_config(config)
  if (file.exists(config$output_dir)) stop("Preserve existing preparation; use status/run for continuation.")
  engine <- .shift_engine(config)
  .shift_prepare(config, engine)
}
.shift_prepare <- function(config, engine) {
  root <- config$output_dir
  if (file.exists(root) || !dir.create(root, recursive = TRUE)) stop("Use a new X5-shift output root.")
  dir.create(file.path(root, "plans")); .aim1_rcc_json(config, file.path(root, "configuration.json"))
  plans <- list(); reserved <- character(); current_key <- NA_character_
  tryCatch({
    for (key in .shift_keys) {
      current_key <- key
      plan <- .shift_fun(engine, "prepare_aim1_plan")(list(validation_dir = config$validation_dir,
        output_dir = file.path(root, "packets", key), master_seed = config$seeds[[key]],
        R = 2000L, scenario_ids = c("H0", "H1"),
        prior_rng_schedule_files = .shift_priors(config, engine, reserved),
        M_source = "validated_aim2", sensitivity = key))
      schedule <- file.path(root, "plans", paste0(key, "_rng_schedule.csv"))
      .shift_csv(plan$rng_schedule, schedule); reserved <- c(reserved, schedule)
      .shift_fun(engine, "validate_aim1_plan")(plan)
      if (isTRUE(plan$test_only) || plan$spec$M != 155L ||
          !identical(plan$spec$methods, c("support", "planning_only")) ||
          plan$validation_status != "passing" || nrow(plan$rng_schedule) != 48000L ||
          !is.null(plan$tasks$conduct_id)) stop("Unqualified or incorrectly paired X5-shift plan.")
      .shift_save(plan, file.path(root, "plans", paste0(key, ".rds"))); plans[[key]] <- plan
    }
    preview <- aim1_shift_rcc_preview(config); tasks <- .shift_assignments(plans, preview)
    rng <- .shift_bind(lapply(plans, `[[`, "rng_schedule"))
    if (nrow(rng) != 96000L || anyDuplicated(rng$rng_state)) stop("Unexpected or repeated X5-shift component states.")
    .shift_csv(preview, file.path(root, "batch_schedule.csv"))
    .shift_csv(tasks, file.path(root, "requested_tasks.csv"))
    .shift_csv(rng, file.path(root, "rng_schedule.csv"))
    frozen <- list(schema = "tsahec_aim1_x5_shift_study_v1", config = config,
      plan_files = .shift_fp(file.path(root, "plans", paste0(.shift_keys, ".rds"))),
      source = .shift_fp(.shift_sources()),
      inputs = .shift_fp(unique(c(.shift_input_files(config), .shift_priors(config, engine)))),
      files = .shift_fp(c(file.path(root, c("configuration.json", "batch_schedule.csv",
        "requested_tasks.csv", "rng_schedule.csv")), reserved)), runtime = .aim1_rcc_ns()$.aim1_runtime())
    frozen$signature <- .shift_sig(frozen); .shift_save(frozen, file.path(root, "frozen.rds"))
    .aim1_rcc_json(list(status = "prepared_not_started", packets = 8000L, batches = 40L,
      method_executions_requested = 16000L, component_states = 96000L,
      executed_packets = 0L, executed_method_analyses = 0L, study_signature = frozen$signature),
      file.path(root, "preparation.json"))
    message("Prepared 40 batches / 8000 paired-method packets / 16000 analyses; executed: 0.")
    root
  }, error = function(error) {
    .shift_save(list(message = conditionMessage(error), config = config, current_key = current_key,
      prepared_plan_keys = names(plans), reserved_schedules = reserved, patients_generated = 0L),
      file.path(root, "prepare_failure.rds"))
    stop(error)
  })
}
.shift_read <- function(output_dir) {
  root <- normalizePath(output_dir, mustWork = TRUE)
  if (file.exists(file.path(root, "prepare_failure.rds")) || !file.exists(file.path(root, "preparation.json"))) {
    stop("X5-shift preparation is incomplete; preserve its reservations and inspect.")
  }
  frozen <- readRDS(file.path(root, "frozen.rds"))
  if (!identical(frozen$schema, "tsahec_aim1_x5_shift_study_v1") ||
      !identical(frozen$signature, .shift_sig(frozen[setdiff(names(frozen), "signature")]))) stop("Frozen X5-shift identity changed.")
  config <- .shift_check_config(frozen$config)
  prepared <- jsonlite::read_json(file.path(root, "preparation.json"), simplifyVector = TRUE)
  if (!identical(prepared$status, "prepared_not_started") || prepared$batches != 40L ||
      prepared$packets != 8000L || prepared$method_executions_requested != 16000L ||
      prepared$component_states != 96000L || !identical(prepared$study_signature, frozen$signature) ||
      !identical(config$output_dir, root) || !identical(frozen$source, .shift_fp(.shift_sources())) ||
      !identical(frozen$runtime, .aim1_rcc_ns()$.aim1_runtime())) stop("X5-shift configuration/source/runtime drift.")
  for (x in list(frozen$files, frozen$plan_files, frozen$inputs)) {
    if (!identical(x, .shift_fp(x$path))) stop("X5-shift plan, input or registry drift.")
  }
  schedule <- utils::read.csv(file.path(root, "batch_schedule.csv"), stringsAsFactors = FALSE)
  tasks <- utils::read.csv(file.path(root, "requested_tasks.csv"), stringsAsFactors = FALSE,
    na.strings = c("", "NA"), colClasses = c(conduct_id = "character"))
  if (!isTRUE(all.equal(schedule, aim1_shift_rcc_preview(config), check.attributes = FALSE, tolerance = 0)) ||
      nrow(tasks) != 8000L || anyDuplicated(tasks$task_id) || anyDuplicated(tasks$packet_id) ||
      !identical(as.integer(table(factor(tasks$batch_id, levels = 1:40))), rep(200L, 40L)) ||
      any(!is.na(tasks$conduct_id))) stop("X5-shift batch/task manifest changed.")
  list(root = root, frozen = frozen, schedule = schedule, tasks = tasks)
}
.shift_plan <- function(study, key) {
  readRDS(study$frozen$plan_files$path[match(paste0(key, ".rds"), basename(study$frozen$plan_files$path))])
}

run_aim1_shift_rcc_batch <- function(output_dir, batch_id) {
  study <- .shift_read(output_dir)
  if (!is.numeric(batch_id) || length(batch_id) != 1L || is.na(batch_id) || !batch_id %in% 1:40) stop("Use batch ID 1:40.")
  engine <- .shift_engine(study$frozen$config)
  .shift_run_batch(study, as.integer(batch_id), engine)
}
.shift_run_batch <- function(study, batch_id, engine) {
  tasks <- study$tasks[study$tasks$batch_id == batch_id, , drop = FALSE]
  key <- unique(tasks$plan_key); stopifnot(length(key) == 1L)
  plan <- .shift_plan(study, key); .shift_fun(engine, "validate_aim1_plan")(plan)
  directory <- file.path(study$root, "batches", sprintf("batch_%03d", batch_id))
  dir.create(directory, recursive = TRUE, showWarnings = FALSE)
  .aim1_rcc_lock(file.path(directory, "execution.lock"), {
    tasks$status <- "not_started"; tasks$error <- NA_character_
    started <- proc.time()[["elapsed"]]; completed_before <- 0L; final_verified <- FALSE
    save_progress <- function() {
      .shift_save(list(batch_id = batch_id, study_signature = study$frozen$signature,
        tasks = tasks, elapsed_seconds = proc.time()[["elapsed"]] - started,
        completed_before = completed_before, final_verified = final_verified,
        updated_utc = format(Sys.time(), tz = "UTC", usetz = TRUE)), file.path(directory, "progress.rds"))
    }
    for (i in seq_len(nrow(tasks))) {
      task <- .shift_fun(engine, ".aim1_task")(plan, tasks$setting_id[i], tasks$scenario_id[i], tasks$replicate_id[i])
      rows <- .aim1_rcc_read_completion(.aim1_rcc_packet_path(plan, task), plan, task, study$frozen$signature)
      if (!is.null(rows)) { tasks$status[i] <- "completed"; completed_before <- completed_before + 1L }
    }
    save_progress()
    for (i in which(tasks$status != "completed")) {
      task <- .shift_fun(engine, ".aim1_task")(plan, tasks$setting_id[i], tasks$scenario_id[i], tasks$replicate_id[i])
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
        cat(sprintf("Batch %d: %d/200 packets / %d/400 method analyses saved; %.1f seconds\n",
          batch_id, sum(tasks$status == "completed"), 2L * sum(tasks$status == "completed"),
          proc.time()[["elapsed"]] - started)); flush.console()
      }, error = function(error) {
        tasks$status[i] <<- "execution_error"; tasks$error[i] <<- conditionMessage(error)
        save_progress(); stop(error)
      })
    }
    .shift_fun(engine, ".aim1_rcc_recheck")(); .shift_read(study$root)
    final_verified <- TRUE; save_progress(); invisible(tasks)
  })
}
aim1_shift_rcc_status <- function(output_dir) {
  study <- .shift_read(output_dir)
  do.call(rbind, lapply(1:40, function(id) {
    path <- file.path(study$root, "batches", sprintf("batch_%03d", id), "progress.rds")
    if (!file.exists(path)) return(data.frame(batch_id = id, completed = 0L, failed = 0L,
      remaining = 200L, completed_analyses = 0L, remaining_analyses = 400L,
      elapsed_seconds = 0, checkpoint = "not_started"))
    p <- readRDS(path); wanted <- study$tasks[study$tasks$batch_id == id, , drop = FALSE]
    if (!identical(p$study_signature, study$frozen$signature) || !identical(p$tasks$task_id, wanted$task_id) ||
        any(!p$tasks$status %in% c("not_started", "running", "completed", "execution_error"))) stop("Changed X5-shift progress receipt.")
    n <- sum(p$tasks$status == "completed")
    data.frame(batch_id = id, completed = n, failed = sum(p$tasks$status == "execution_error"),
      remaining = 200L - n, completed_analyses = 2L * n, remaining_analyses = 2L * (200L - n),
      elapsed_seconds = p$elapsed_seconds,
      checkpoint = if (n == 200L && isTRUE(p$final_verified)) "completed" else "incomplete")
  }))
}
collect_aim1_shift_rcc <- function(output_dir) {
  study <- .shift_read(output_dir); engine <- .shift_engine(study$frozen$config)
  .shift_collect(study, engine)
}
.shift_collect <- function(study, engine) {
  .aim1_rcc_lock(file.path(study$root, "collection.lock"), {
    plans <- setNames(lapply(.shift_keys, function(key) .shift_plan(study, key)), .shift_keys)
    for (plan in plans) .shift_fun(engine, "validate_aim1_plan")(plan)
    tasks <- study$tasks; records <- vector("list", nrow(tasks))
    for (i in seq_len(nrow(tasks))) {
      plan <- plans[[tasks$plan_key[i]]]
      task <- .shift_fun(engine, ".aim1_task")(plan, tasks$setting_id[i], tasks$scenario_id[i], tasks$replicate_id[i])
      path <- .aim1_rcc_packet_path(plan, task)
      failed <- file.exists(file.path(path, "failure.rds"))
      rows <- if (failed) NULL else .aim1_rcc_read_completion(path, plan, task, study$frozen$signature)
      tasks$status[i] <- if (failed) "execution_error" else if (is.null(rows)) "not_started" else "completed"
      records[[i]] <- rows
    }
    .shift_csv(tasks, file.path(study$root, "task_status.csv"))
    if (!all(tasks$status == "completed")) stop("Incomplete X5-shift execution; no final tables exported.")
    rows <- do.call(rbind, records); rownames(rows) <- NULL
    if (nrow(rows) != 16000L || anyDuplicated(paste(rows$packet_id, rows$method)) ||
        any(!rows$method %in% c("support", "planning_only"))) stop("Missing, duplicated or foreign method rows.")
    status <- aim1_shift_rcc_status(study$root)
    if (any(status$checkpoint != "completed")) stop("A batch has not completed its final check.")
    target <- file.path(study$root, "tables"); receipt_path <- file.path(study$root, "collection.rds")
    if (file.exists(target)) {
      if (!file.exists(receipt_path)) stop("Preserve partial table output and inspect before recovery.")
      receipt <- readRDS(receipt_path)
      if (!identical(receipt$signature, .shift_sig(receipt[setdiff(names(receipt), "signature")])) ||
          !identical(receipt$study_signature, study$frozen$signature) ||
          !identical(receipt$records_signature, .shift_sig(rows)) ||
          !identical(receipt$files, .shift_fp(receipt$files$path))) stop("X5-shift collection changed.")
      return(invisible(receipt))
    }
    old <- study$frozen$config$primary_results_dir
    tables <- summarize_aim1_shift_tables(rows, tasks,
      file.path(old, "method_records.csv"), file.path(old, "task_status.csv"))
    if (any(tables$status$execution_status != "complete")) stop("Combined shift results are incomplete.")
    if (!dir.create(target)) stop("Cannot create X5-shift table output.")
    .shift_csv(rows, file.path(study$root, "method_records.csv"))
    for (name in names(tables)) .shift_csv(tables[[name]], file.path(target, paste0("x5_shift_", name, ".csv")))
    .shift_fun(engine, ".aim1_rcc_recheck")(); .shift_read(study$root)
    receipt <- list(schema = "tsahec_aim1_x5_shift_collection_v1", study_signature = study$frozen$signature,
      requested_packets = 8000L, completed_packets = nrow(tasks), method_rows = nrow(rows),
      records_signature = .shift_sig(rows),
      files = .shift_fp(c(file.path(study$root, c("method_records.csv", "task_status.csv")), list.files(target, full.names = TRUE))))
    receipt$signature <- .shift_sig(receipt); .shift_save(receipt, receipt_path); invisible(receipt)
  })
}
