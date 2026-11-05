# Fixed-input Aim 1 contracts. Sections 7.1/7.2 and Tables 3--7.
# This first implementation is debug-only and supports stable primary baselines.

.aim1_methods <- c("support", "matching", "planning_only", "rct_only")

.aim1_sources <- function() {
  unique(c(tsah_source_files("design"), "R/load_aim1.R",
    "R/simulation/prototype_data.R", "R/simulation/simulation_audit.R",
    "R/design/aim1_methods.R", "R/simulation/aim1_plan.R",
    "R/simulation/aim1_records.R", "R/simulation/aim1_replicate.R"))
}

.aim1_runtime <- function() {
  packages <- c("brglm2", "detectseparation", "jsonlite")
  list(R = R.version.string, platform = R.version$platform,
       packages = setNames(vapply(packages, function(p) as.character(utils::packageVersion(p)),
                                 character(1)), packages))
}

.aim1_fingerprints <- function(paths) {
  if (!is.character(paths) || anyNA(paths) || anyDuplicated(paths) ||
      any(!file.exists(paths))) stop("Missing or duplicate Aim 1 source/registry file.", call. = FALSE)
  data.frame(path = normalizePath(paths, mustWork = TRUE),
             md5 = unname(tools::md5sum(paths)), stringsAsFactors = FALSE)
}

.aim1_spec <- function(spec) {
  required <- c("n_S", "x", "M", "n_H", "scenario_ids", "settings", "methods",
    "R", "B", "B_boot", "master_seed", "manuscript_commit", "output_dir", "M_source",
    "kappa", "rho_min", "xi", "alpha_star", "p0", "p1")
  optional <- c("prior_rng_schedule_files", "plan_name")
  if (!is.list(spec) || is.null(names(spec)) || anyDuplicated(names(spec)) ||
      !all(required %in% names(spec)) || any(!names(spec) %in% c(required, optional))) {
    stop("Supply the documented explicit Aim 1 specification.", call. = FALSE)
  }
  for (name in c("n_S", "x", "M", "n_H", "R", "B", "B_boot", "master_seed")) {
    prototype_count(spec[[name]], name, if (name %in% c("n_H", "x")) 0L else 1L)
    spec[[name]] <- as.integer(spec[[name]])
  }
  if (spec$n_S != 68L || spec$x <= 28L || spec$x >= 45L || spec$B_boot < 2L) {
    stop("This fixed-input interface requires n_S=68, continuation x in 29:44, positive M and B_boot>=2.", call. = FALSE)
  }
  if (!identical(spec$M_source, "supplied_debug")) {
    stop("Only supplied_debug M is supported; formal Aim 2 handoff is not implemented here.", call. = FALSE)
  }
  if (!is.character(spec$scenario_ids) || !length(spec$scenario_ids) ||
      anyNA(spec$scenario_ids) || anyDuplicated(spec$scenario_ids) ||
      any(!spec$scenario_ids %in% c("H0", "H1"))) stop("Declare H0/H1 scenario IDs.")
  spec$scenario_ids <- c("H0", "H1")[c("H0", "H1") %in% spec$scenario_ids]
  if (!is.character(spec$methods) || length(spec$methods) != 4L ||
      anyDuplicated(spec$methods) || !setequal(spec$methods, .aim1_methods)) {
    stop("Declare exactly the four Aim 1 methods.", call. = FALSE)
  }
  spec$methods <- .aim1_methods
  fixed <- c(kappa = .50, rho_min = .10, xi = .50, alpha_star = .05, p0 = .45, p1 = .60)
  for (name in names(fixed)) {
    value <- spec[[name]]
    if (!is.numeric(value) || length(value) != 1L || !is.finite(value) || value != fixed[[name]]) {
      stop("Unsupported primary Aim 1 setting: ", name, call. = FALSE)
    }
    spec[[name]] <- as.numeric(value)
  }
  if (!is.list(spec$settings) || !length(spec$settings) || is.null(names(spec$settings)) ||
      anyNA(names(spec$settings)) || anyDuplicated(names(spec$settings)) ||
      any(!grepl("^[A-Za-z0-9_-]+$", names(spec$settings)))) stop("Use named setting specifications.")
  for (id in names(spec$settings)) {
    z <- spec$settings[[id]]
    if (!is.list(z) || !setequal(names(z), c("lambda", "baseline_profile")) ||
        anyDuplicated(names(z)) || !identical(z$baseline_profile, "stable") ||
        !is.numeric(z$lambda) || length(z$lambda) != 1L || !is.finite(z$lambda) ||
        z$lambda < 0 || z$lambda > 1) {
      stop("Only an explicit stable baseline profile is implemented; shift is not silently substituted.", call. = FALSE)
    }
    spec$settings[[id]] <- list(lambda = as.numeric(z$lambda), baseline_profile = "stable")
  }
  spec$manuscript_commit <- .target_rule_commit(spec$manuscript_commit)
  spec$output_dir <- .complete_audit_directory(spec$output_dir, must_be_new = FALSE)
  if (is.null(spec$prior_rng_schedule_files)) spec$prior_rng_schedule_files <- character()
  if (!is.character(spec$prior_rng_schedule_files) || anyNA(spec$prior_rng_schedule_files) ||
      anyDuplicated(spec$prior_rng_schedule_files) || any(!file.exists(spec$prior_rng_schedule_files))) {
    stop("Supply existing unique prior RNG schedule CSVs.", call. = FALSE)
  }
  spec$prior_rng_schedule_files <- if (length(spec$prior_rng_schedule_files)) {
    normalizePath(spec$prior_rng_schedule_files, mustWork = TRUE)
  } else character()
  if (is.null(spec$plan_name)) spec$plan_name <- "aim1_fixed_input_debug"
  if (!is.character(spec$plan_name) || length(spec$plan_name) != 1L ||
      is.na(spec$plan_name) || !grepl("^[A-Za-z0-9_-]+$", spec$plan_name)) stop("Invalid plan_name.")
  spec[c(required, optional)]
}

# Purpose: freeze inputs, prospective pairing, task IDs and component states.
# Input: explicit debug specification. Output: signed Aim1Plan, no patient data.
# Truth integration and RNG-state allocation are deterministic preparatory work.
prepare_aim1_plan <- function(spec) {
  require_prototype_dependencies()
  spec <- .aim1_spec(spec)
  truths <- setNames(lapply(spec$scenario_ids, function(id) {
    calibrate_prototype_truth(list(scenario = id, p0 = spec$p0, p1 = spec$p1,
      beta_X = c(.02, .12, -.15, -.02, .28, -.08)))
  }), spec$scenario_ids)
  tasks <- expand.grid(replicate_id = seq_len(spec$R), scenario_id = spec$scenario_ids,
                       setting_id = names(spec$settings), KEEP.OUT.ATTRS = FALSE,
                       stringsAsFactors = FALSE)
  tasks$task_id <- paste(tasks$setting_id, tasks$scenario_id,
                        sprintf("%05d", tasks$replicate_id), sep = "__")
  tasks$packet_id <- paste0("packet-", vapply(seq_len(nrow(tasks)), function(i) {
    substr(.target_rule_md5(list(task = tasks$task_id[i], seed = spec$master_seed,
      fixed = spec[c("n_S", "x", "M", "n_H")], setting = spec$settings[[tasks$setting_id[i]]])), 1L, 16L)
  }, character(1)))
  shared_names <- c("stage1_baselines", "historical_baselines", "trial_baselines",
    "planning_prediction", "allocation_initial", "allocation_remaining",
    "trial_outcomes", "historical_outcomes")
  state <- make_prototype_streams(spec$master_seed)[[1L]]
  streams <- setNames(vector("list", nrow(tasks)), tasks$task_id)
  schedule <- list()
  for (i in seq_len(nrow(tasks))) {
    shared <- list(); methods <- setNames(vector("list", 4L), .aim1_methods)
    owners <- c(rep("shared", length(shared_names)), rep(.aim1_methods, each = 2L))
    components <- c(shared_names, rep(c("bootstrap_hybrid", "bootstrap_cc"), 4L))
    for (j in seq_along(components)) {
      if (owners[j] == "shared") shared[[components[j]]] <- state else {
        methods[[owners[j]]][[components[j]]] <- state
      }
      schedule[[length(schedule) + 1L]] <- data.frame(task_id = tasks$task_id[i],
        packet_id = tasks$packet_id[i], setting_id = tasks$setting_id[i],
        scenario_id = tasks$scenario_id[i], replicate_id = tasks$replicate_id[i],
        owner = owners[j], component = components[j], rng_state = paste(state, collapse = ":"))
      state <- parallel::nextRNGStream(state)
    }
    streams[[i]] <- list(shared = shared, methods = methods)
  }
  schedule <- do.call(rbind, schedule)
  prior <- unique(unlist(lapply(spec$prior_rng_schedule_files, function(path) {
    z <- utils::read.csv(path, stringsAsFactors = FALSE)
    if (!"rng_state" %in% names(z) || !is.character(z$rng_state) || anyNA(z$rng_state)) {
      stop("Malformed prior RNG schedule: ", path, call. = FALSE)
    }
    z$rng_state
  }), use.names = FALSE))
  if (anyDuplicated(schedule$rng_state) || any(schedule$rng_state %in% prior)) {
    stop("Aim 1 component states overlap a declared prior schedule.", call. = FALSE)
  }
  source <- list(manuscript_commit = spec$manuscript_commit,
    fingerprints = .aim1_fingerprints(.aim1_sources()),
    prior_rng_fingerprints = .aim1_fingerprints(spec$prior_rng_schedule_files),
    prior_rng_coverage = "Only the explicitly supplied schedules were checked.")
  payload <- list(schema = "tsah_aim1_plan_v1", spec = spec, tasks = tasks,
    truths = truths, streams = streams, rng_schedule = schedule, source = source,
    runtime = .aim1_runtime(),
    pairing_policy = list(baselines = "shared_ID_and_order_within_task",
      planning = "one_working_Normal_bank_support_and_matching_selectors",
      support_plan_only = "identical_forecast_and_initial_allocation",
      outcomes = "independent_uniform_per_ID_and_arm_shared_across_methods_after_all_locks",
      bootstrap = "method_specific_component_states"),
    test_only = TRUE, M_source = "supplied_debug", calibration_status = "not_calibrated",
    validation_status = "not_performed", x_source = "supplied_fixed_input")
  payload$plan_id <- paste0(spec$plan_name, "-", substr(.target_rule_md5(payload), 1L, 16L))
  payload$signature <- .target_rule_md5(payload)
  structure(payload, class = "tsah_aim1_plan")
}

validate_aim1_plan <- function(plan) {
  if (!inherits(plan, "tsah_aim1_plan") || !is.list(plan) ||
      !identical(plan$schema, "tsah_aim1_plan_v1") ||
      !identical(plan$test_only, TRUE) || !identical(plan$M_source, "supplied_debug") ||
      !identical(plan$calibration_status, "not_calibrated") ||
      !identical(plan$validation_status, "not_performed") ||
      !identical(plan$signature, .target_rule_md5(unclass(plan)[setdiff(names(plan), "signature")]))) {
    stop("Aim 1 plan changed or has unsupported scientific qualification.", call. = FALSE)
  }
  if (!identical(plan$spec, .aim1_spec(plan$spec)) ||
      !identical(plan$source$fingerprints, .aim1_fingerprints(plan$source$fingerprints$path)) ||
      !identical(plan$source$prior_rng_fingerprints, .aim1_fingerprints(plan$source$prior_rng_fingerprints$path)) ||
      !identical(plan$runtime, .aim1_runtime())) {
    stop("Aim 1 configuration, source, prior registry or runtime drift.", call. = FALSE)
  }
  invisible(TRUE)
}

.aim1_task <- function(plan, setting_id, scenario_id, replicate_id) {
  prototype_count(replicate_id, "replicate_id", 1L)
  index <- which(plan$tasks$setting_id == setting_id & plan$tasks$scenario_id == scenario_id &
                   plan$tasks$replicate_id == replicate_id)
  if (length(index) != 1L) stop("Task is not in the frozen Aim 1 plan.", call. = FALSE)
  task <- as.list(plan$tasks[index, , drop = FALSE])
  task$lambda <- plan$spec$settings[[setting_id]]$lambda
  task$truth <- plan$truths[[scenario_id]]
  task
}

.aim1_config <- function(plan, task) {
  s <- plan$spec
  config <- prototype_config(scenario = task$scenario_id, n_S = s$n_S, x = s$x,
    M = s$M, n_H = s$n_H, lambda = task$lambda, kappa = s$kappa,
    rho_min = s$rho_min, xi = s$xi, B = s$B, B_boot = s$B_boot, seed = s$master_seed)
  config$r_L <- 28L; config$r_U <- 45L
  config$p0 <- s$p0; config$p1 <- s$p1; config$alpha_star <- s$alpha_star
  config$manuscript_commit <- s$manuscript_commit
  config$run_type <- "aim1_fixed_input_debug"
  config$test_only <- TRUE
  config$input_interpretation <- "Supplied fixed x/M; unconditional Stage 1 baselines, no Stage 1 Y or gate."
  validate_prototype_config(config)
  config
}
