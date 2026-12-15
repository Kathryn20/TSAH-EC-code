# RCC orchestration for the seven prespecified fixed-input sensitivities.
# The statistical functions and original R4000 validation authority are reused.

.supp_keys <- c("kappa_030", "kappa_070", "rho_min_025", "no_truncation",
  "omit_x5", "historical_minus_020", "historical_plus_020")
.supp_sig <- function(x) .aim1_rcc_sig(x)
.supp_save <- function(x, path) .aim1_rcc_save(x, path)
.supp_csv <- function(x, path) .aim1_rcc_csv(x, path)
.supp_fp <- function(paths) .aim1_rcc_fingerprints(paths)
.supp_fun <- function(engine, name) get(name, engine, inherits = TRUE)
.supp_path <- function(path) {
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
.supp_bind <- function(rows) {
  columns <- unique(unlist(lapply(rows, names), use.names = FALSE))
  rows <- lapply(rows, function(x) {
    for (name in setdiff(columns, names(x))) x[[name]] <- NA
    x[columns]
  })
  result <- do.call(rbind, rows); rownames(result) <- NULL; result
}
.supp_sensitivity_output <- function(table) {
  # An unresolved indicator has bounds, not a uniquely estimated rejection rate.
  if (all(c("unresolved_n", "rejection_mcse_pp") %in% names(table))) {
    unknown <- table$unresolved_n > 0L
    table$rejection_mcse_pp[unknown] <- NA_real_
    if ("rejection_pct" %in% names(table)) table$rejection_pct[unknown] <- NA_real_
  }
  table
}
.supp_sources <- function() {
  files <- file.path(.supplementary_root, c("user/supplementary_rcc.R",
    "R/simulation/aim1_rcc_engine.R", "R/simulation/aim1_rcc.R",
    "R/simulation/supplementary_rcc.R", "R/reporting/supplementary_tables.R"))
  files <- c(files, list.files(file.path(.supplementary_root, "scripts/server_supplementary"),
    pattern = "[.](R|sh|sbatch)$", full.names = TRUE))
  normalizePath(sort(unique(files)), mustWork = TRUE)
}

# Pure inputs; the seven streams are not allocated until explicit preparation.
supplementary_rcc_config <- function(validation_review_dir, primary_results_dir,
    output_dir, seeds, prior_rng_schedule_files = character()) {
  if (!is.numeric(seeds) || length(seeds) != 7L || anyNA(seeds) ||
      is.null(names(seeds)) || !setequal(names(seeds), .supp_keys) ||
      anyDuplicated(names(seeds)) || anyDuplicated(seeds) ||
      any(!is.finite(seeds) | seeds < 1 | seeds != floor(seeds) | seeds >= .Machine$integer.max)) {
    stop("Supply seven distinct prespecified integer seeds named by sensitivity.")
  }
  if (!is.character(prior_rng_schedule_files) || anyNA(prior_rng_schedule_files) ||
      anyDuplicated(prior_rng_schedule_files)) stop("Supply unique additional prior schedule paths.")
  review <- .supp_path(validation_review_dir)
  primary <- .supp_path(primary_results_dir)
  output <- .supp_path(output_dir)
  if (any(vapply(c(review, primary), function(p) output == p || startsWith(output, paste0(p, "/")), logical(1)))) {
    stop("Use a supplementary output separate from original primary and validation inputs.")
  }
  list(schema = "tsahec_supplementary_rcc_config_v1", validation_review_dir = review,
    validation_dir = file.path(review, "workflow"),
    primary_results_dir = primary,
    output_dir = output, seeds = setNames(as.integer(seeds[.supp_keys]), .supp_keys),
    expected = list(n_S = 70L, x = 42L, n_H = 300L, M = 155L, B = 1000L, B_boot = 1000L),
    R = 2000L, batch_size = 200L,
    prior_rng_schedule_files = vapply(prior_rng_schedule_files, .aim1_rcc_path, character(1), USE.NAMES = FALSE),
    save_policy = "light_success_preserved_shared_conduct_full_error")
}
.supp_setting_rows <- function() {
  keys <- c(.supp_keys, "mild_baseline_shift")
  choices <- .aim1_rcc_ns()$aim1_sensitivity_settings()
  changed <- c("kappa", "kappa", "rho_min", "weight_truncation", "source_covariates",
    "historical_logit_shift", "historical_logit_shift", "stage2_x5_mean")
  data.frame(sensitivity = keys, changed_field = changed,
    changed_value = vapply(seq_along(keys), function(i) paste(choices[[keys[i]]][[changed[i]]], collapse = ","), character(1)),
    application = c("operational checkpoint", "operational checkpoint",
      "planning and operational CC minimum; final EC mixing cap 0.75",
      "planning, operational and final weighting",
      "planning, operational and final Source PS; DGP retains X5",
      "historical control logit only", "historical control logit only", "Stage 2 X5 mean only"),
    lambda = .50, method = c(rep("support", 7L), "support|planning_only"),
    n_S = 70L, x = 42L, M = 155L, n_H = 300L, R = 2000L, B = 1000L, B_boot = 1000L,
    new_scenario_analyses = c(rep(4000L, 7L), 0L),
    result_source = c(rep("new_supplementary", 7L), "completed_Table7"), stringsAsFactors = FALSE)
}
.supp_check_config <- function(config) {
  if (!is.list(config) || anyDuplicated(names(config)) ||
      !identical(config$schema, "tsahec_supplementary_rcc_config_v1")) stop("Unknown supplementary configuration.")
  rebuilt <- do.call(supplementary_rcc_config, config[c("validation_review_dir",
    "primary_results_dir", "output_dir", "seeds", "prior_rng_schedule_files")])
  if (!identical(config, rebuilt)) stop("Supplementary configuration or budget changed.")
  config
}
supplementary_rcc_preview <- function(config) {
  .supp_check_config(config)
  id <- 0L
  rows <- lapply(.supp_keys, function(key) {
    paired <- key %in% .supp_keys[1:2]
    do.call(rbind, lapply(if (paired) "paired_H0_H1" else c("H0", "H1"), function(scenario) {
      ids <- id + 1:10; id <<- id + 10L
      data.frame(batch_id = ids, sensitivity = key, scenario_mode = scenario,
        replicate_first = seq.int(1L, 1801L, 200L), replicate_last = seq.int(200L, 2000L, 200L),
        replicate_units = 200L, scenario_analyses = if (paired) 400L else 200L,
        methods_per_scenario = 1L, shared_conduct_pairs = if (paired) 200L else 0L,
        within_pair_order = if (paired) "H0_then_H1" else "not_applicable",
        table_targets = if (paired) "S2,S5" else "S2", execution_status = "planning_only")
    }))
  })
  result <- do.call(rbind, rows); rownames(result) <- NULL; result
}
.supp_assignments <- function(plans, preview) {
  if (!identical(names(plans), .supp_keys)) stop("Require exactly the seven sensitivity plans in declared order.")
  rows <- lapply(.supp_keys, function(key) {
    tasks <- .aim1_rcc_task_metadata(plans[[key]])
    tasks$plan_key <- key
    tasks$batch_id <- vapply(seq_len(nrow(tasks)), function(i) {
      hit <- preview$sensitivity == key &
        (preview$scenario_mode == tasks$scenario_id[i] | preview$scenario_mode == "paired_H0_H1") &
        tasks$replicate_id[i] >= preview$replicate_first & tasks$replicate_id[i] <= preview$replicate_last
      if (sum(hit) != 1L) stop("Each sensitivity task needs exactly one batch.")
      preview$batch_id[hit]
    }, integer(1))
    tasks
  })
  tasks <- .supp_bind(rows)
  tasks <- tasks[order(tasks$batch_id, tasks$replicate_id, match(tasks$scenario_id, c("H0", "H1"))), ]
  rownames(tasks) <- NULL
  if (nrow(tasks) != 28000L || anyDuplicated(tasks$task_id) || anyDuplicated(tasks$packet_id) ||
      !identical(as.integer(table(factor(tasks$batch_id, levels = 1:120))),
        c(rep(400L, 20L), rep(200L, 100L))) ||
      any(table(tasks$sensitivity, tasks$scenario_id) != 2000L)) stop("Missing, duplicate or overlapping supplementary tasks.")
  for (key in .supp_keys[1:2]) {
    paired <- tasks[tasks$sensitivity == key, ]
    if (anyNA(paired$conduct_id) || any(table(paired$conduct_id) != 2L) ||
        any(vapply(split(paired$batch_id, paired$conduct_id), function(x) length(unique(x)) != 1L, logical(1)))) {
      stop("H0/H1 conduct pairs must stay in the same batch.")
    }
  }
  tasks
}

.supp_validation_records <- function(config) {
  file <- file.path(config$validation_dir, "trial_records.csv")
  if (!file.exists(file)) stop("The original validation trial_records.csv is required for S3: ", file)
  file
}
.supp_check_primary <- function(config) {
  root <- config$primary_results_dir
  frozen <- readRDS(file.path(root, "frozen.rds"))
  receipt <- readRDS(file.path(root, "collection.rds"))
  if (!identical(frozen$schema, "tsahec_aim1_rcc_study_v1") ||
      !identical(frozen$signature, .supp_sig(frozen[setdiff(names(frozen), "signature")])) ||
      !identical(receipt$signature, .supp_sig(receipt[setdiff(names(receipt), "signature")])) ||
      !identical(receipt$study_signature, frozen$signature) ||
      !identical(frozen$config$expected, config$expected) || frozen$config$R != 2000L ||
      !identical(.supp_path(frozen$config$validation_review_dir), config$validation_review_dir) ||
      !identical(.supp_path(frozen$config$validation_dir), config$validation_dir) ||
      receipt$requested_packets != 16000L || receipt$completed_packets != 16000L || receipt$method_rows != 56000L) {
    stop("Require the completed original primary Aim 1 collection.")
  }
  for (x in list(frozen$source, frozen$files, frozen$plan_files, receipt$files)) {
    if (!identical(x, .supp_fp(x$path))) stop("Original primary inputs/results changed.")
  }
  paths <- file.path(root, c("frozen.rds", "collection.rds", "configuration.json",
    "method_records.csv", "task_status.csv", "rng_schedule.csv"))
  unique(c(paths, .supp_validation_records(config)))
}
.supp_engine <- function(config) {
  engine <- .aim1_rcc_load_engine(config, .supp_sources())
  .supp_check_primary(config)
  engine
}
.supp_priors <- function(config, engine, reserved = character()) {
  primary <- list.files(config$primary_results_dir, pattern = "^.*rng_schedule[.]csv$",
    recursive = TRUE, full.names = TRUE)
  if (!length(primary)) stop("No original primary RNG schedules were found.")
  local <- file.path(.supplementary_root, "provenance/local_test_rng_schedule.csv")
  if (!file.exists(local)) stop("The deployment's local-test RNG reservation file is missing.")
  original <- readRDS(file.path(config$primary_results_dir, "frozen.rds"))$config$prior_rng_schedule_files
  paths <- unique(c(config$prior_rng_schedule_files, .supp_fun(engine, ".aim1_rcc_prior_files"),
    original, primary, local, reserved))
  if (any(!file.exists(paths))) stop("An inherited or supplied prior RNG schedule is missing.")
  paths
}
prepare_supplementary_rcc <- function(config) {
  config <- .supp_check_config(config)
  if (file.exists(config$output_dir)) stop("Preserve the existing supplementary output; use status/run for continuation.")
  engine <- .supp_engine(config) # genuine authority before output/RNG creation
  .supp_prepare(config, engine, .supp_sources())
}
.supp_prepare <- function(config, engine, sources) {
  root <- config$output_dir
  if (file.exists(root) || !dir.create(root, recursive = TRUE)) stop("Use a new supplementary output root.")
  dir.create(file.path(root, "plans"))
  .aim1_rcc_json(config, file.path(root, "configuration.json"))
  plans <- list(); reserved <- character(); current_key <- NA_character_
  tryCatch({
    for (key in .supp_keys) {
      current_key <- key
      input <- list(validation_dir = config$validation_dir, output_dir = file.path(root, "packets", key),
        master_seed = config$seeds[[key]], R = 2000L, scenario_ids = c("H0", "H1"),
        prior_rng_schedule_files = .supp_priors(config, engine, reserved),
        M_source = "validated_aim2", sensitivity = key)
      plan <- .supp_fun(engine, "prepare_aim1_plan")(input)
      schedule <- file.path(root, "plans", paste0(key, "_rng_schedule.csv"))
      .supp_csv(plan$rng_schedule, schedule)
      reserved <- c(reserved, schedule)
      .supp_fun(engine, "validate_aim1_plan")(plan)
      if (isTRUE(plan$test_only) || plan$spec$M != 155L || !identical(plan$spec$methods, "support") ||
          plan$validation_status != "passing" || plan$spec$sensitivity != key) stop("Unqualified sensitivity plan.")
      .supp_save(plan, file.path(root, "plans", paste0(key, ".rds")))
      plans[[key]] <- plan
    }
    preview <- supplementary_rcc_preview(config)
    tasks <- .supp_assignments(plans, preview)
    rng <- .supp_bind(lapply(plans, `[[`, "rng_schedule"))
    if (nrow(rng) != 256000L || anyDuplicated(rng$rng_state)) stop("Unexpected supplementary RNG budget or duplicate states.")
    .supp_csv(preview, file.path(root, "batch_schedule.csv"))
    .supp_csv(tasks, file.path(root, "requested_tasks.csv"))
    .supp_csv(rng, file.path(root, "rng_schedule.csv"))
    plan_paths <- file.path(root, "plans", paste0(.supp_keys, ".rds"))
    frozen <- list(schema = "tsahec_supplementary_study_v1", config = config,
      plan_files = .supp_fp(plan_paths), source = .supp_fp(sources),
      inputs = .supp_fp(unique(c(.supp_check_primary(config), .supp_priors(config, engine)))),
      files = .supp_fp(c(file.path(root, c("configuration.json", "batch_schedule.csv", "requested_tasks.csv", "rng_schedule.csv")), reserved)),
      runtime = .aim1_rcc_ns()$.aim1_runtime())
    frozen$signature <- .supp_sig(frozen)
    .supp_save(frozen, file.path(root, "frozen.rds"))
    .aim1_rcc_json(list(status = "prepared_not_started", batches = 120L,
      scenario_analyses = 28000L, shared_conduct_pairs = 4000L, component_states = nrow(rng),
      executed_analyses = 0L, study_signature = frozen$signature), file.path(root, "preparation.json"))
    message("Prepared 120 supplementary batches / 28000 analyses; executed: 0.")
    root
  }, error = function(error) {
    .supp_save(list(message = conditionMessage(error), config = config,
      prepared_plan_keys = names(plans), current_key = current_key,
      reserved_schedules = reserved, patients_generated = 0L),
      file.path(root, "prepare_failure.rds"))
    stop(error)
  })
}
.supp_read <- function(output_dir) {
  root <- normalizePath(output_dir, mustWork = TRUE)
  if (file.exists(file.path(root, "prepare_failure.rds")) || !file.exists(file.path(root, "preparation.json"))) {
    stop("Supplementary preparation did not finish; preserve its reservations and inspect the failure.")
  }
  frozen <- readRDS(file.path(root, "frozen.rds"))
  if (!identical(frozen$schema, "tsahec_supplementary_study_v1") ||
      !identical(frozen$signature, .supp_sig(frozen[setdiff(names(frozen), "signature")]))) stop("Supplementary frozen identity changed.")
  prepared <- jsonlite::read_json(file.path(root, "preparation.json"), simplifyVector = TRUE)
  if (!identical(prepared$status, "prepared_not_started") ||
      !identical(prepared$study_signature, frozen$signature) ||
      prepared$batches != 120L || prepared$scenario_analyses != 28000L || prepared$component_states != 256000L) {
    stop("Supplementary preparation receipt differs from its frozen study.")
  }
  config <- .supp_check_config(frozen$config)
  if (!identical(root, config$output_dir) ||
      !identical(frozen$source, .supp_fp(.supp_sources())) ||
      !identical(frozen$runtime, .aim1_rcc_ns()$.aim1_runtime())) stop("Supplementary source/configuration/runtime drift.")
  for (x in list(frozen$files, frozen$plan_files, frozen$inputs)) {
    if (!identical(x, .supp_fp(x$path))) stop("Supplementary plan, input or registry drift.")
  }
  schedule <- utils::read.csv(file.path(root, "batch_schedule.csv"), stringsAsFactors = FALSE)
  tasks <- utils::read.csv(file.path(root, "requested_tasks.csv"), stringsAsFactors = FALSE)
  if (!isTRUE(all.equal(schedule, supplementary_rcc_preview(config), check.attributes = FALSE)) ||
      nrow(tasks) != 28000L || anyDuplicated(tasks$task_id) || anyDuplicated(tasks$packet_id) ||
      !identical(as.integer(table(factor(tasks$batch_id, levels = 1:120))), c(rep(400L, 20L), rep(200L, 100L)))) {
    stop("Supplementary batch/task manifest changed.")
  }
  list(root = root, frozen = frozen, tasks = tasks, schedule = schedule)
}
.supp_plan <- function(study, key) {
  readRDS(study$frozen$plan_files$path[match(paste0(key, ".rds"), basename(study$frozen$plan_files$path))])
}
.supp_read_completion <- function(path, plan, task, signature) {
  rows <- .aim1_rcc_read_completion(path, plan, task, signature)
  if (is.null(rows)) return(NULL)
  conduct_path <- .supp_fun(.aim1_rcc_ns(), ".aim1_shared_conduct_path")(plan, task)
  if (!is.null(conduct_path)) {
    saved <- readRDS(file.path(path, "completion.rds"))
    if (is.null(saved$shared_conduct) || !file.exists(conduct_path) ||
        !identical(saved$shared_conduct$conduct_id, task$conduct_id) ||
        !identical(saved$shared_conduct$md5, unname(tools::md5sum(conduct_path)))) {
      stop("Shared-conduct cache is missing or changed.")
    }
  }
  rows
}
.supp_compute_packet <- function(engine, plan, task, path, signature) {
  conduct_path <- .supp_fun(engine, ".aim1_shared_conduct_path")(plan, task)
  if (is.null(conduct_path)) return(.aim1_rcc_compute_packet(engine, plan, task, path, signature))
  if (!dir.create(path, recursive = TRUE)) stop("Cannot create sensitivity packet output.")
  context <- new.env(parent = emptyenv()); context$results <- list()
  started <- proc.time()[["elapsed"]]; stage <- "shared_conduct"
  tryCatch({
    if (!file.exists(conduct_path)) {
      dir.create(dirname(conduct_path), recursive = TRUE, showWarnings = FALSE)
      claim <- paste0(conduct_path, ".lock")
      if (!dir.create(claim, showWarnings = FALSE)) stop("Shared conduct is already reserved; inspect its owner: ", claim)
      on.exit(unlink(claim, recursive = TRUE), add = TRUE)
    }
    shared <- .supp_fun(engine, ".aim1_shared_conduct")(plan, task, conduct_path, context)
    packet <- shared$packet; conduct <- shared$conduct
    context$packet <- packet; context$conduct <- conduct
    baseline <- .supp_sig(packet$data[c("stage1", "historical", "trial_candidates")])
    stage <- "scenario_outcomes"
    packet$outcome_bank <- .supp_fun(engine, "aim1_make_outcome_bank")(packet$data, task$truth,
      packet$config, packet$streams$shared); context$packet <- packet
    method <- "support"; stage <- "final_analysis"; method_start <- proc.time()[["elapsed"]]
    streams <- c(packet$streams$shared, packet$streams$methods[[method]])
    value <- .supp_fun(engine, ".aim1_execute_method")(plan, task, method, packet,
      conduct$implementations[[method]], streams, conduct$audits[[method]])
    context$results[[method]] <- value
    elapsed <- proc.time()[["elapsed"]] - method_start + conduct$timings[[method]]
    rows <- .supp_fun(engine, "aim1_method_record")(plan, task, method, packet$config, value,
      elapsed, audit_path = file.path(path, "completion.rds"))
    saved <- list(schema = "tsahec_aim1_rcc_packet_v1", status = "completed", study_signature = signature,
      plan_signature = plan$signature, task_id = task$task_id, packet_id = task$packet_id,
      method_records = rows, component_states = plan$streams[[task$task_id]],
      identities = list(support = list(locked_ids = .supp_sig(value$analysis$locked_ids),
        allocation = .supp_sig(value$implementation$allocation), outcomes = .supp_sig(value$outcomes$pairing))),
      baseline_signature = baseline, outcome_bank_signature = packet$outcome_bank$signature,
      shared_conduct = shared$reference, elapsed_seconds = proc.time()[["elapsed"]] - started)
    saved$signature <- .supp_sig(saved)
    .supp_save(saved, file.path(path, "completion.rds")); rows
  }, error = function(error) {
    .supp_save(list(schema = "tsahec_supplementary_failure_v1", status = "execution_error",
      study_signature = signature, plan_signature = plan$signature, task = task, stage = stage,
      message = conditionMessage(error), context = as.list(context), build_partial = error$aim1_partial_packet,
      component_states = plan$streams[[task$task_id]], statistical_decision_assigned = FALSE), file.path(path, "failure.rds"))
    stop(error)
  })
}

run_supplementary_rcc_batch <- function(output_dir, batch_id) {
  study <- .supp_read(output_dir)
  if (!is.numeric(batch_id) || length(batch_id) != 1L || is.na(batch_id) || !batch_id %in% 1:120) stop("Use batch ID 1:120.")
  engine <- .supp_engine(study$frozen$config)
  .supp_run_batch(study, as.integer(batch_id), engine)
}
.supp_run_batch <- function(study, batch_id, engine) {
  tasks <- study$tasks[study$tasks$batch_id == batch_id, , drop = FALSE]
  key <- unique(tasks$plan_key); stopifnot(length(key) == 1L)
  plan <- .supp_plan(study, key)
  .supp_fun(engine, "validate_aim1_plan")(plan)
  directory <- file.path(study$root, "batches", sprintf("batch_%03d", batch_id))
  dir.create(directory, recursive = TRUE, showWarnings = FALSE)
  .aim1_rcc_lock(file.path(directory, "execution.lock"), {
    tasks$status <- "not_started"; tasks$error <- NA_character_
    started <- proc.time()[["elapsed"]]; completed_before <- 0L; final_verified <- FALSE
    progress <- function() .supp_save(list(batch_id = batch_id, study_signature = study$frozen$signature,
      tasks = tasks, elapsed_seconds = proc.time()[["elapsed"]] - started, completed_before = completed_before,
      final_verified = final_verified, updated_utc = format(Sys.time(), tz = "UTC", usetz = TRUE)), file.path(directory, "progress.rds"))
    for (i in seq_len(nrow(tasks))) {
      task <- .supp_fun(engine, ".aim1_task")(plan, tasks$setting_id[i], tasks$scenario_id[i], tasks$replicate_id[i])
      path <- .aim1_rcc_packet_path(plan, task)
      if (!is.null(.supp_read_completion(path, plan, task, study$frozen$signature))) {
        tasks$status[i] <- "completed"; completed_before <- completed_before + 1L
      }
    }
    progress()
    for (i in which(tasks$status != "completed")) {
      task <- .supp_fun(engine, ".aim1_task")(plan, tasks$setting_id[i], tasks$scenario_id[i], tasks$replicate_id[i])
      path <- .aim1_rcc_packet_path(plan, task)
      if (dir.exists(path)) {
        preserved <- paste0(path, ".interrupted-", format(Sys.time(), "%Y%m%dT%H%M%S"), "-", Sys.getpid())
        if (!file.rename(path, preserved)) stop("Cannot preserve interrupted packet.")
      }
      tasks$status[i] <- "running"; progress()
      tryCatch({
        .supp_compute_packet(engine, plan, task, path, study$frozen$signature)
        .supp_read_completion(path, plan, task, study$frozen$signature)
        tasks$status[i] <- "completed"; progress()
        cat(sprintf("Batch %d: %d/%d scenario analyses saved; %.1f seconds\n", batch_id,
          sum(tasks$status == "completed"), nrow(tasks), proc.time()[["elapsed"]] - started)); flush.console()
      }, error = function(error) {
        tasks$status[i] <<- "execution_error"; tasks$error[i] <<- conditionMessage(error); progress(); stop(error)
      })
    }
    .supp_fun(engine, ".aim1_rcc_recheck")()
    .supp_read(study$root)
    final_verified <- TRUE; progress(); invisible(tasks)
  })
}
supplementary_rcc_status <- function(output_dir) {
  study <- .supp_read(output_dir)
  do.call(rbind, lapply(1:120, function(id) {
    wanted <- study$tasks[study$tasks$batch_id == id, , drop = FALSE]
    path <- file.path(study$root, "batches", sprintf("batch_%03d", id), "progress.rds")
    if (!file.exists(path)) return(data.frame(batch_id = id, completed = 0L, failed = 0L,
      remaining = nrow(wanted), elapsed_seconds = 0, checkpoint = "not_started"))
    p <- readRDS(path)
    if (!identical(p$study_signature, study$frozen$signature) || !identical(p$tasks$task_id, wanted$task_id) ||
        any(!p$tasks$status %in% c("not_started", "running", "completed", "execution_error"))) stop("Changed supplementary progress receipt.")
    data.frame(batch_id = id, completed = sum(p$tasks$status == "completed"), failed = sum(p$tasks$status == "execution_error"),
      remaining = sum(p$tasks$status != "completed"), elapsed_seconds = p$elapsed_seconds,
      checkpoint = if (all(p$tasks$status == "completed") && isTRUE(p$final_verified)) "completed" else "incomplete")
  }))
}

collect_supplementary_rcc <- function(output_dir) {
  study <- .supp_read(output_dir)
  engine <- .supp_engine(study$frozen$config)
  .supp_collect(study, engine)
}
.supp_collect <- function(study, engine) {
  .aim1_rcc_lock(file.path(study$root, "collection.lock"), {
    plans <- setNames(lapply(.supp_keys, function(key) .supp_plan(study, key)), .supp_keys)
    for (plan in plans) .supp_fun(engine, "validate_aim1_plan")(plan)
    tasks <- study$tasks; records <- vector("list", nrow(tasks))
    for (i in seq_len(nrow(tasks))) {
      plan <- plans[[tasks$plan_key[i]]]
      task <- .supp_fun(engine, ".aim1_task")(plan, tasks$setting_id[i], tasks$scenario_id[i], tasks$replicate_id[i])
      path <- .aim1_rcc_packet_path(plan, task)
      failed <- file.exists(file.path(path, "failure.rds"))
      rows <- if (failed) NULL else .supp_read_completion(path, plan, task, study$frozen$signature)
      tasks$status[i] <- if (failed) "execution_error" else if (is.null(rows)) "not_started" else "completed"
      records[[i]] <- rows
    }
    .supp_csv(tasks, file.path(study$root, "task_status.csv"))
    if (!all(tasks$status == "completed")) stop("Incomplete supplementary execution: status retained, no final export.")
    rows <- do.call(rbind, records); rownames(rows) <- NULL
    if (nrow(rows) != 28000L || anyDuplicated(paste(rows$packet_id, rows$method)) ||
        any(rows$method != "support")) stop("Missing, duplicate or foreign supplementary method rows.")
    status <- supplementary_rcc_status(study$root)
    if (any(status$checkpoint != "completed")) stop("A batch has not completed its final source/authority check.")
    target <- file.path(study$root, "tables")
    receipt_path <- file.path(study$root, "collection.rds")
    if (file.exists(target)) {
      if (!file.exists(receipt_path)) stop("Preserve partial supplementary table output and inspect before recovery.")
      receipt <- readRDS(receipt_path)
      if (!identical(receipt$signature, .supp_sig(receipt[setdiff(names(receipt), "signature")])) ||
          !identical(receipt$study_signature, study$frozen$signature) ||
          !identical(receipt$records_signature, .supp_sig(rows)) ||
          !identical(receipt$files, .supp_fp(receipt$files$path))) stop("Supplementary collection changed.")
      return(invisible(receipt))
    }
    tables <- .supp_fun(engine, "summarize_aim1_tables")(rows, tasks)
    if (nrow(tables$sensitivity) != 14L || nrow(tables$lock_timing) != 2L) stop("Supplementary table cell coverage differs.")
    cfg <- study$frozen$config
    diagnostics <- summarize_supplementary_diagnostics(file.path(cfg$primary_results_dir, "method_records.csv"),
      file.path(cfg$primary_results_dir, "task_status.csv"), .supp_validation_records(cfg))
    if (any(diagnostics$status$execution_status != "complete")) stop("Existing-result diagnostics are incomplete.")
    if (!dir.create(target)) stop("Cannot create supplementary table output.")
    .supp_csv(rows, file.path(study$root, "method_records.csv"))
    .supp_csv(.supp_sensitivity_output(tables$sensitivity), file.path(target, "tableS2_sensitivity.csv"))
    .supp_csv(tables$lock_timing, file.path(target, "tableS5_lock_timing.csv"))
    .supp_csv(diagnostics$tableS3_fallback_limits, file.path(target, "tableS3_fallback_limits.csv"))
    .supp_csv(diagnostics$tableS4_bootstrap_se, file.path(target, "tableS4_bootstrap_se.csv"))
    .supp_csv(.supp_setting_rows(), file.path(target, "tableS1_settings.csv"))
    .supp_csv(tables$status[tables$status$table %in% c("sensitivity", "lock_timing"), ], file.path(target, "new_run_status.csv"))
    .supp_csv(diagnostics$status, file.path(target, "existing_result_status.csv"))
    .supp_fun(engine, ".aim1_rcc_recheck")(); .supp_read(study$root)
    receipt <- list(schema = "tsahec_supplementary_collection_v1", study_signature = study$frozen$signature,
      requested_analyses = 28000L, completed_analyses = nrow(rows), records_signature = .supp_sig(rows),
      files = .supp_fp(c(file.path(study$root, c("method_records.csv", "task_status.csv")), list.files(target, full.names = TRUE))))
    receipt$signature <- .supp_sig(receipt); .supp_save(receipt, receipt_path)
    invisible(receipt)
  })
}
