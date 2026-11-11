# Fixed-input Aim 1 contracts. Sections 7.1/7.2 and Tables 3--7.
# Historical debug inputs and formal validation handoff use separate contracts.

.aim1_methods <- c("support", "matching", "planning_only", "rct_only")

.aim1_conduct_components <- function() {
  c("stage1_baselines", "historical_baselines", "trial_baselines",
    "planning_prediction", "allocation_initial", "allocation_remaining")
}

.aim1_sources <- function() {
  tsah_source_files("aim1")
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

.aim1_validated_spec <- function(input, receipt) {
  required <- c("validation_dir", "output_dir", "master_seed", "R", "scenario_ids",
    "prior_rng_schedule_files", "M_source")
  if (!is.list(input) || anyDuplicated(names(input)) ||
      !all(required %in% names(input)) || any(!names(input) %in% c(required, "sensitivity"))) {
    stop("Supply inputs from aim1_validated_config() and the original Validation directory.", call. = FALSE)
  }
  ref <- design_reference_parameters()
  sensitivity <- input[["sensitivity"]]
  profile <- .aim1_sensitivity_profile(sensitivity)
  settings <- if (is.null(sensitivity)) {
    lapply(c(high = .80, moderate = .50, low = .20), function(lambda) {
      list(lambda = lambda, baseline_profile = "stable")
    })
  } else setNames(list(list(lambda = .50, baseline_profile = profile$baseline_profile)), sensitivity)
  spec <- c(ref[c("n_S", "n_H", "kappa", "rho_min", "xi", "alpha_star", "p0", "p1")],
    input[setdiff(required, "validation_dir")],
    list(x = receipt$x, M = receipt$M, B = receipt$B, B_boot = receipt$B_boot,
      manuscript_commit = receipt$manuscript_commit, validation_dir = receipt$workflow_dir,
      settings = settings, methods = profile$methods, plan_name = "aim1_validated"))
  if (!is.null(sensitivity)) spec$sensitivity <- sensitivity
  spec
}

.aim1_spec <- function(spec) {
  required <- c("n_S", "x", "M", "n_H", "scenario_ids", "settings", "methods",
    "R", "B", "B_boot", "master_seed", "manuscript_commit", "output_dir", "M_source",
    "kappa", "rho_min", "xi", "alpha_star", "p0", "p1")
  optional <- c("prior_rng_schedule_files", "plan_name")
  validated <- is.list(spec) && identical(spec[["M_source"]], "validated_aim2")
  if (validated) optional <- c(optional, "validation_dir", "sensitivity")
  if (!is.list(spec) || is.null(names(spec)) || anyDuplicated(names(spec)) ||
      !all(required %in% names(spec)) || any(!names(spec) %in% c(required, optional))) {
    stop("Supply the documented explicit Aim 1 specification.", call. = FALSE)
  }
  for (name in c("n_S", "x", "M", "n_H", "R", "B", "B_boot", "master_seed")) {
    prototype_count(spec[[name]], name, if (name %in% c("n_H", "x")) 0L else 1L)
    spec[[name]] <- as.integer(spec[[name]])
  }
  if (validated) {
    ref <- design_reference_parameters()
    if (!identical(spec$n_S, ref$n_S) || !identical(spec$x, ref$x_for_aim1) ||
        !identical(spec$n_H, ref$n_H) || !identical(spec$manuscript_commit, ref$manuscript_commit) ||
        !spec$M %in% ref$candidates || spec$R != 2000L || spec$B != 1000L || spec$B_boot != 1000L ||
        is.null(spec[["validation_dir"]])) {
      stop("Validated Aim 1 requires the current fixed inputs and R=2000, B=B_boot=1000.", call. = FALSE)
    }
  } else if (spec$n_S != 68L || spec$x <= 28L || spec$x >= 45L || spec$B_boot < 2L) {
    stop("This fixed-input interface requires n_S=68, continuation x in 29:44, positive M and B_boot>=2.", call. = FALSE)
  }
  if (!validated && !identical(spec$M_source, "supplied_debug")) {
    stop("Use supplied_debug M or a passing formal Aim 2 Validation handoff.", call. = FALSE)
  }
  if (!is.character(spec$scenario_ids) || !length(spec$scenario_ids) ||
      anyNA(spec$scenario_ids) || anyDuplicated(spec$scenario_ids) ||
      any(!spec$scenario_ids %in% c("H0", "H1"))) stop("Declare H0/H1 scenario IDs.")
  spec$scenario_ids <- c("H0", "H1")[c("H0", "H1") %in% spec$scenario_ids]
  methods <- .aim1_sensitivity_profile(spec[["sensitivity"]])$methods
  if (!is.character(spec$methods) || anyDuplicated(spec$methods) || !setequal(spec$methods, methods)) {
    stop("Declare exactly the applicable Aim 1 methods.", call. = FALSE)
  }
  spec$methods <- methods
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
        anyDuplicated(names(z)) ||
        !identical(z$baseline_profile, .aim1_sensitivity_profile(spec[["sensitivity"]])$baseline_profile) ||
        !is.numeric(z$lambda) || length(z$lambda) != 1L || !is.finite(z$lambda) ||
        z$lambda < 0 || z$lambda > 1) {
      stop("Supply the baseline profile and overlap specified for this Aim 1 setting.", call. = FALSE)
    }
    spec$settings[[id]] <- list(lambda = as.numeric(z$lambda), baseline_profile = z$baseline_profile)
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
  spec[c(required, intersect(optional, names(spec)))]
}

# Purpose: freeze inputs, prospective pairing, task IDs and component states.
# Input: explicit debug specification or validated configuration. Output: signed Aim1Plan.
# Truth integration and RNG-state allocation are deterministic preparatory work.
prepare_aim1_plan <- function(spec) {
  require_prototype_dependencies()
  handoff <- if (is.list(spec) && identical(spec[["M_source"]], "validated_aim2")) {
    .aim1_read_validated_handoff(spec[["validation_dir"]])
  } else NULL
  if (!is.null(handoff)) spec <- .aim1_validated_spec(spec, handoff$receipt)
  spec <- .aim1_spec(spec)
  if (!is.null(handoff) && spec$master_seed %in% handoff$reserved_seeds) {
    stop("Aim 1 requires a seed distinct from formal Calibration and Validation.", call. = FALSE)
  }
  truths <- setNames(lapply(spec$scenario_ids, function(id) {
    .aim1_apply_sensitivity_truth(calibrate_prototype_truth(list(scenario = id,
      p0 = spec$p0, p1 = spec$p1, beta_X = c(.02, .12, -.15, -.02, .28, -.08))),
      spec[["sensitivity"]])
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
  conduct_components <- .aim1_conduct_components()
  paired_conduct <- isTRUE(spec[["sensitivity"]] %in% c("kappa_030", "kappa_070"))
  conduct_owner <- seq_len(nrow(tasks))
  if (paired_conduct) {
    pair <- paste(tasks$setting_id, tasks$replicate_id, sep = "__")
    conduct_owner <- match(pair, pair)
    tasks$conduct_id <- sub("^packet-", "conduct-", tasks$packet_id[conduct_owner])
  }
  shared_names <- c(conduct_components, "trial_outcomes", "historical_outcomes")
  state <- make_prototype_streams(spec$master_seed)[[1L]]
  streams <- setNames(vector("list", nrow(tasks)), tasks$task_id)
  methods <- spec$methods
  schedule <- vector("list", nrow(tasks) * (length(shared_names) + 2L * length(methods)))
  row <- 0L
  for (i in seq_len(nrow(tasks))) {
    shared <- list(); method_streams <- setNames(vector("list", length(methods)), methods)
    owners <- c(rep("shared", length(shared_names)), rep(methods, each = 2L))
    components <- c(shared_names, rep(c("bootstrap_hybrid", "bootstrap_cc"), length(methods)))
    for (j in seq_along(components)) {
      if (conduct_owner[i] != i && components[j] %in% conduct_components) {
        shared[[components[j]]] <- streams[[conduct_owner[i]]]$shared[[components[j]]]
        next
      }
      if (owners[j] == "shared") shared[[components[j]]] <- state else {
        method_streams[[owners[j]]][[components[j]]] <- state
      }
      row <- row + 1L
      schedule[[row]] <- data.frame(task_id = tasks$task_id[i],
        packet_id = tasks$packet_id[i], setting_id = tasks$setting_id[i],
        scenario_id = tasks$scenario_id[i], replicate_id = tasks$replicate_id[i],
        owner = owners[j], component = components[j], rng_state = paste(state, collapse = ":"))
      if (paired_conduct) schedule[[row]]$conduct_id <- tasks$conduct_id[i]
      state <- parallel::nextRNGStream(state)
    }
    streams[[i]] <- list(shared = shared, methods = method_streams)
  }
  schedule <- do.call(rbind, schedule[seq_len(row)])
  prior <- unique(unlist(lapply(spec$prior_rng_schedule_files, function(path) {
    z <- utils::read.csv(path, stringsAsFactors = FALSE)
    if (!"rng_state" %in% names(z) || !is.character(z$rng_state) || anyNA(z$rng_state)) {
      stop("Malformed prior RNG schedule: ", path, call. = FALSE)
    }
    z$rng_state
  }), use.names = FALSE))
  if (anyDuplicated(schedule$rng_state) || any(schedule$rng_state %in% c(prior, handoff$prior_states))) {
    stop("Aim 1 component states overlap a declared prior schedule.", call. = FALSE)
  }
  source <- list(manuscript_commit = spec$manuscript_commit,
    fingerprints = .aim1_fingerprints(.aim1_sources()),
    prior_rng_fingerprints = .aim1_fingerprints(spec$prior_rng_schedule_files),
    prior_rng_coverage = if (is.null(handoff)) "Only the explicitly supplied schedules were checked." else
      "The formal Calibration and Validation schedules and supplied schedules were checked.")
  payload <- list(schema = "tsah_aim1_plan_v1", spec = spec, tasks = tasks,
    truths = truths, streams = streams, rng_schedule = schedule, source = source,
    runtime = .aim1_runtime(),
    pairing_policy = list(baselines = "shared_ID_and_order_within_task",
      planning = "one_working_Normal_bank_support_and_matching_selectors",
      support_plan_only = "identical_forecast_and_initial_allocation",
      outcomes = "independent_uniform_per_ID_and_arm_shared_across_methods_after_all_locks",
      bootstrap = "method_specific_component_states"),
    test_only = is.null(handoff), M_source = spec$M_source,
    calibration_status = if (is.null(handoff)) "not_calibrated" else "calibrated",
    validation_status = if (is.null(handoff)) "not_performed" else "passing",
    x_source = "supplied_fixed_input")
  if (paired_conduct) {
    payload$pairing_policy$lock_timing <- paste(
      "Tasks with the same conduct_id share outcome-blind conduct.",
      "The first scenario owns the conduct rows in the RNG schedule.",
      "Each scenario has its own outcome and bootstrap states."
    )
  }
  if (!is.null(handoff)) payload$validation_handoff <- handoff$receipt
  payload$plan_id <- paste0(spec$plan_name, "-", substr(.target_rule_md5(payload), 1L, 16L))
  payload$signature <- .target_rule_md5(payload)
  structure(payload, class = "tsah_aim1_plan")
}

validate_aim1_plan <- function(plan) {
  if (!inherits(plan, "tsah_aim1_plan") || !is.list(plan) ||
      !identical(plan$schema, "tsah_aim1_plan_v1") ||
      !identical(plan$signature, .target_rule_md5(unclass(plan)[setdiff(names(plan), "signature")]))) {
    stop("Aim 1 plan changed or has unsupported scientific qualification.", call. = FALSE)
  }
  if (!identical(plan$spec, .aim1_spec(plan$spec)) ||
      !identical(plan$source$fingerprints$path, normalizePath(.aim1_sources(), mustWork = TRUE)) ||
      !identical(plan$source$fingerprints, .aim1_fingerprints(plan$source$fingerprints$path)) ||
      !identical(plan$source$prior_rng_fingerprints, .aim1_fingerprints(plan$source$prior_rng_fingerprints$path)) ||
      !identical(plan$runtime, .aim1_runtime())) {
    stop("Aim 1 configuration, source, prior registry or runtime drift.", call. = FALSE)
  }
  if (identical(plan$spec$M_source, "validated_aim2")) {
    handoff <- .aim1_read_validated_handoff(plan$spec$validation_dir)
    input <- plan$spec[c("validation_dir", "output_dir", "master_seed", "R", "scenario_ids",
      "prior_rng_schedule_files", "M_source", intersect("sensitivity", names(plan$spec)))]
    if (!identical(plan$validation_handoff, handoff$receipt) ||
        !identical(plan$spec, .aim1_spec(.aim1_validated_spec(input, handoff$receipt))) ||
        plan$spec$master_seed %in% handoff$reserved_seeds ||
        any(plan$rng_schedule$rng_state %in% handoff$prior_states) ||
        !identical(plan$M_source, "validated_aim2") || !identical(plan$test_only, FALSE) ||
        !identical(plan$calibration_status, "calibrated") || !identical(plan$validation_status, "passing")) {
      stop("The Aim 1 plan disagrees with its qualified Validation handoff.", call. = FALSE)
    }
  } else if (!identical(plan$M_source, "supplied_debug") || !identical(plan$test_only, TRUE) ||
      !identical(plan$calibration_status, "not_calibrated") ||
      !identical(plan$validation_status, "not_performed") || !is.null(plan$validation_handoff)) {
    stop("Aim 1 debug plan has unsupported scientific qualification.", call. = FALSE)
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
  if (isTRUE(plan$test_only)) {
    config$r_L <- 28L; config$r_U <- 45L
  } else {
    ref <- design_reference_parameters()
    config$r_L <- ref$r_L; config$r_U <- ref$r_U
    config$manuscript_project <- ref$manuscript_project
    config$target_status <- "validated_aim2_lookup"
    config$budget_interpretation <- "Prespecified Aim 1 analysis budget."
  }
  config$p0 <- s$p0; config$p1 <- s$p1; config$alpha_star <- s$alpha_star
  config$manuscript_commit <- s$manuscript_commit
  config$run_type <- if (isTRUE(plan$test_only)) "aim1_fixed_input_debug" else "aim1_validated_fixed_input"
  config$test_only <- plan$test_only
  config$input_interpretation <- if (isTRUE(plan$test_only)) {
    "Supplied fixed x/M; unconditional Stage 1 baselines, no Stage 1 Y or gate."
  } else "Fixed x=42 and validated M(42); unconditional Stage 1 baselines."
  config <- .aim1_apply_sensitivity_config(config, s[["sensitivity"]])
  validate_prototype_config(config)
  config
}
