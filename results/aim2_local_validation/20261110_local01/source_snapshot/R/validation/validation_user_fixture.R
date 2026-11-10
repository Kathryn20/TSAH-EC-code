# Explicit local workflow fixture from a saved debug candidate, never a winner.
# The production validation loader supplies the validators and integrity helpers.
# Reading/freezing this bundle allocates no streams and generates no patients.

.local_validation_fixture_fingerprints <- function(value, name) {
  if (!is.data.frame(value) || !identical(names(value), c("path", "md5")) ||
      !nrow(value) || !is.character(value$path) || !is.character(value$md5) ||
      anyNA(value) || anyDuplicated(value$path) ||
      !identical(value$path, sort(value$path)) ||
      any(!grepl("^(/|[A-Za-z]:[/\\\\])", value$path)) ||
      any(!grepl("^[0-9a-f]{32}$", value$md5))) {
    stop("Invalid canonical ", name, " fingerprints.", call. = FALSE)
  }
  invisible(TRUE)
}

# Bind the unchanged engine by repository-relative path. The original run may
# have used an isolated checkout; its absolute paths/hashes stay archived.
.local_validation_fixture_engine_binding <- function(archived, verify_sources = TRUE,
                                                     saved = NULL) {
  .local_validation_fixture_fingerprints(archived, "archived calibration source")
  relative <- sort(.validation_engine_source_paths())
  if (!length(relative) || anyDuplicated(relative) ||
      any(grepl("^(/|[A-Za-z]:[/\\\\])", relative))) {
    stop("The local fixture needs canonical relative engine paths.", call. = FALSE)
  }
  index <- vapply(relative, function(path) {
    found <- which(endsWith(archived$path, paste0("/", path)))
    if (length(found) != 1L) {
      stop("The original calibration does not identify one engine source: ", path,
           call. = FALSE)
    }
    found
  }, integer(1))
  roots <- substr(archived$path[index], 1L,
                  nchar(archived$path[index]) - nchar(relative) - 1L)
  if (length(unique(roots)) != 1L) {
    stop("Original engine fingerprints mix different source roots.", call. = FALSE)
  }
  expected <- data.frame(relative_path = relative,
    archived_path = archived$path[index], archived_md5 = archived$md5[index],
    stringsAsFactors = FALSE)
  if (verify_sources) {
    live <- trial_batch_source_fingerprints(relative)
    live_index <- match(normalizePath(relative, winslash = "/", mustWork = TRUE), live$path)
    if (anyNA(live_index) || !identical(live$md5[live_index], expected$archived_md5)) {
      stop("The statistical engine differs from the original debug calibration.", call. = FALSE)
    }
    expected$path <- live$path[live_index]
    expected$md5 <- live$md5[live_index]
  } else {
    if (!is.data.frame(saved) ||
        !identical(names(saved), c(names(expected), "path", "md5")) ||
        !identical(saved[names(expected)], expected)) {
      stop("Stored engine provenance differs from the original calibration.", call. = FALSE)
    }
    .local_validation_fixture_fingerprints(saved[c("path", "md5")], "stored engine")
    if (!identical(saved$md5, expected$archived_md5)) {
      stop("Stored live engines do not match the original engine hashes.", call. = FALSE)
    }
    expected <- saved
  }
  expected
}

# Read the two original sealed artifacts and their actual saved RNG schedule.
# No original source is loaded, rehashed in place, translated or rewritten.
.local_validation_fixture_origin <- function(calibration_plan_path, candidate_id) {
  .batch4_string(candidate_id, "candidate_id")
  if (!is.character(calibration_plan_path) || length(calibration_plan_path) != 1L ||
      is.na(calibration_plan_path) || !file.exists(calibration_plan_path) ||
      dir.exists(calibration_plan_path)) {
    stop("Supply the saved local calibration_plan.rds file.", call. = FALSE)
  }
  plan_path <- normalizePath(calibration_plan_path, winslash = "/", mustWork = TRUE)
  if (!identical(basename(plan_path), "calibration_plan.rds")) {
    stop("The source must be an explicit calibration_plan.rds artifact.", call. = FALSE)
  }
  search_path <- file.path(dirname(plan_path), "workflow", "search_spec.rds")
  rng_path <- file.path(dirname(plan_path), "workflow", "rng_schedule.csv")
  if (!file.exists(search_path) || !file.exists(rng_path)) {
    stop("The original debug workflow/search_spec.rds and rng_schedule.csv are required.",
         call. = FALSE)
  }
  plan <- readRDS(plan_path)
  if (!is.list(plan) || !identical(plan$schema, "tsah_local_calibration_plan_v1") ||
      !identical(plan$test_only, TRUE) ||
      !identical(plan$calibration_status, "not_calibrated") ||
      !identical(plan$validation_status, "not_performed") ||
      !identical(plan$plan_signature,
        .simulation_signature(plan[setdiff(names(plan), "plan_signature")]))) {
    stop("Invalid or changed original local Calibration plan.", call. = FALSE)
  }
  validate_calibration_preparation(plan$preparation)
  input <- plan$input
  if (input$null_max != .05 || input$alternative_min != .80) {
    stop("The local Validation fixture uses the prespecified .05/.80 MC targets.", call. = FALSE)
  }
  budget <- list(R = .simulation_count(input$R_calibration, "source R_calibration", 1L, 20L),
    B = .simulation_count(input$B, "source B", 1L, 50L),
    B_boot = .simulation_count(input$B_boot, "source B_boot", 2L, 100L))
  .simulation_count(input$seed, "source calibration seed", 1L)
  search <- readRDS(search_path)
  if (!is.list(search) || !identical(search$schema, "tsah_hybrid_calibration_debug_v1") ||
      !identical(search$test_only, TRUE) || !identical(search$unit_test, FALSE) ||
      !identical(search$calibration_status, "not_calibrated") ||
      !identical(search$validation_status, "not_performed") ||
      !identical(search$integrity_signature,
        .simulation_signature(search[setdiff(names(search), "integrity_signature")])) ||
      !identical(search$search_signature, .simulation_signature(search[setdiff(names(search),
        c("search_signature", "batches", "integrity_signature"))]))) {
    stop("Invalid or changed original debug Calibration search.", call. = FALSE)
  }
  expected_design <- list(manuscript_commit = input$manuscript_commit,
    kappa = input$kappa, rho_min = input$rho_min, alpha_star = input$alpha_star,
    xi = input$xi, source_model = "six_main_effects", cc_cap_rule = "M", test_only = TRUE)
  if (!identical(search$search_id, paste0("local-", substr(plan$plan_signature, 1L, 16L))) ||
      !identical(search$preparation, plan$preparation) ||
      !identical(search$scenarios, plan$scenarios) ||
      !identical(search$base_design_spec, expected_design) ||
      !identical(search$budget, budget) ||
      !identical(search$master_seed, as.integer(input$seed)) ||
      !identical(search$source_fingerprints, plan$source_fingerprints) ||
      !identical(search$runtime_environment, plan$runtime) ||
      !identical(search$prior_rng_sources, plan$prior_rng_sources)) {
    stop("The original local plan and debug search disagree.", call. = FALSE)
  }
  .local_validation_fixture_fingerprints(plan$source_fingerprints, "archived calibration source")
  schedule <- utils::read.csv(rng_path, stringsAsFactors = FALSE)
  expected_schedule <- search$rng_schedule
  if (!is.data.frame(expected_schedule) || !nrow(expected_schedule) ||
      !identical(names(schedule), names(expected_schedule)) ||
      nrow(schedule) != nrow(expected_schedule) ||
      !all(c("scenario_id", "replicate_id", "component", "rng_state") %in% names(schedule)) ||
      !is.character(schedule$rng_state) || anyNA(schedule) ||
      anyDuplicated(schedule$rng_state) ||
      !all(vapply(names(schedule), function(name) {
        identical(as.character(schedule[[name]]), as.character(expected_schedule[[name]]))
      }, logical(1)))) {
    stop("The original saved Calibration RNG schedule changed or differs from its search.",
         call. = FALSE)
  }
  if (!identical(names(search$streams), c("H0", "H1"))) {
    stop("The original search has no complete H0/H1 component streams.", call. = FALSE)
  }
  state_count <- 0L
  for (id in names(search$streams)) {
    if (!identical(names(search$streams[[id]]), as.character(seq_len(budget$R)))) {
      stop("Original Calibration replicate streams differ from the sealed budget.", call. = FALSE)
    }
    for (replicate in names(search$streams[[id]])) {
      streams <- search$streams[[id]][[replicate]]
      .validate_complete_trial_component_streams(streams)
      for (component in names(streams)) {
        row <- which(schedule$scenario_id == id &
          schedule$replicate_id == as.integer(replicate) & schedule$component == component)
        if (length(row) != 1L ||
            !identical(schedule$rng_state[row], paste(streams[[component]], collapse = ":"))) {
          stop("The original Calibration RNG schedule does not match its component states.",
               call. = FALSE)
        }
        state_count <- state_count + 1L
      }
    }
  }
  if (state_count != nrow(schedule)) {
    stop("The original Calibration RNG schedule contains unexpected component states.", call. = FALSE)
  }
  candidate <- plan$preparation$candidates[[candidate_id]]
  if (is.null(candidate) || !identical(candidate$candidate_id, candidate_id)) {
    stop("The explicit candidate_id is absent from the original local Calibration plan.", call. = FALSE)
  }
  rule <- candidate$target_rule
  validate_frozen_target_map(rule, expected_manuscript_commit = input$manuscript_commit)
  if (!identical(rule$rule_id, candidate_id)) {
    stop("The explicit candidate and its complete frozen mapping have different IDs.", call. = FALSE)
  }
  design <- search$base_design_spec
  design$planning_config <- rule$config
  scenarios <- search$scenarios
  if (!identical(names(scenarios), c("H0", "H1"))) {
    stop("The source must retain both frozen H0 and H1 scenarios.", call. = FALSE)
  }
  for (id in names(scenarios)) {
    validate_simulation_scenario(scenarios[[id]])
    validate_complete_trial_inputs(rule, design, scenarios[[id]],
      list(seed = 1L, B = budget$B, B_boot = budget$B_boot,
           mode = "single_complete_trial_debug", test_only = TRUE))
    if (!identical(scenarios[[id]]$scenario_id, id)) {
      stop("The original scenario identity changed.", call. = FALSE)
    }
  }
  implementation <- .validation_implementation_spec(design)
  implementation$B <- budget$B
  implementation$B_boot <- budget$B_boot
  list(manuscript_commit = input$manuscript_commit, target_rule = rule,
    design_spec = design, scenario_specs = scenarios, implementation_spec = implementation,
    origin = list(kind = "explicit_local_calibration_candidate_workflow_fixture",
      candidate_id = candidate_id, selected = FALSE,
      calibration_source_status = "debug_only_not_a_selection_source",
      mapping_scope = "complete_original_continuation_mapping",
      source_calibration_budget = budget, source_calibration_seed = as.integer(input$seed)),
    provenance = list(calibration_plan_path = plan_path,
      calibration_plan_file_md5 = unname(tools::md5sum(plan_path)),
      calibration_plan_signature = plan$plan_signature,
      calibration_search_path = normalizePath(search_path, winslash = "/", mustWork = TRUE),
      calibration_search_file_md5 = unname(tools::md5sum(search_path)),
      calibration_search_signature = search$search_signature,
      calibration_search_integrity_signature = search$integrity_signature,
      calibration_rng_schedule_path = normalizePath(rng_path, winslash = "/", mustWork = TRUE),
      calibration_rng_schedule_file_md5 = unname(tools::md5sum(rng_path)),
      calibration_rng_states = schedule$rng_state,
      archived_calibration_source_fingerprints = plan$source_fingerprints,
      archived_calibration_runtime = plan$runtime))
}

.make_local_validation_fixture <- function(calibration_plan_path, candidate_id, source_files) {
  original <- .local_validation_fixture_origin(calibration_plan_path, candidate_id)
  provenance <- original$provenance
  provenance$engine_source_binding <- .local_validation_fixture_engine_binding(
    provenance$archived_calibration_source_fingerprints)
  provenance$current_source_fingerprints <- trial_batch_source_fingerprints(source_files)
  payload <- c(list(schema = "tsah_local_validation_fixture_v1", mode = "validation_debug"),
    original[setdiff(names(original), "provenance")],
    list(provenance = provenance, runtime_environment = .batch4_environment(),
      test_only = TRUE, not_selected = TRUE, not_calibrated = TRUE,
      calibration_status = "not_calibrated", formal_validation_status = "not_performed",
      qualification = paste("Explicit unselected local debug candidate workflow fixture;",
        "not a qualified calibration winner or formal independent validation.")))
  payload$frozen_design_id <- paste0("local-validation-fixture-",
    substr(.simulation_signature(payload), 1L, 16L))
  payload$bundle_signature <- .simulation_signature(payload)
  validate_local_validation_fixture(payload)
  payload
}

# Recompute the original candidate/configuration binding as well as the seal.
# A coherent new outer checksum cannot promote or replace the original fixture.
validate_local_validation_fixture <- function(bundle, mode = "validation_debug",
                                              verify_sources = TRUE) {
  if (!identical(mode, "validation_debug")) {
    stop("A local workflow fixture cannot enter formal validation.", call. = FALSE)
  }
  .handoff_flag(verify_sources, "verify_sources")
  required <- c("schema", "mode", "manuscript_commit", "target_rule", "design_spec",
    "scenario_specs", "implementation_spec", "origin", "provenance", "runtime_environment",
    "test_only", "not_selected", "not_calibrated", "calibration_status",
    "formal_validation_status", "qualification", "frozen_design_id", "bundle_signature")
  if (!is.list(bundle) || !identical(names(bundle), required) ||
      !identical(bundle$schema, "tsah_local_validation_fixture_v1") ||
      !identical(bundle$mode, "validation_debug") || !identical(bundle$test_only, TRUE) ||
      !identical(bundle$not_selected, TRUE) || !identical(bundle$not_calibrated, TRUE) ||
      !identical(bundle$calibration_status, "not_calibrated") ||
      !identical(bundle$formal_validation_status, "not_performed") ||
      !identical(bundle$qualification, paste(
        "Explicit unselected local debug candidate workflow fixture;",
        "not a qualified calibration winner or formal independent validation.")) ||
      !identical(bundle$bundle_signature,
        .simulation_signature(bundle[setdiff(names(bundle), "bundle_signature")]))) {
    stop("Invalid, relabelled or changed local Validation fixture.", call. = FALSE)
  }
  core <- bundle[setdiff(names(bundle), c("frozen_design_id", "bundle_signature"))]
  if (!identical(bundle$frozen_design_id, paste0("local-validation-fixture-",
      substr(.simulation_signature(core), 1L, 16L)))) {
    stop("The local fixture ID does not match its complete sealed contents.", call. = FALSE)
  }
  original <- .local_validation_fixture_origin(bundle$provenance$calibration_plan_path,
                                               bundle$origin$candidate_id)
  for (name in setdiff(names(original), "provenance")) {
    if (!identical(bundle[[name]], original[[name]])) {
      stop("Local fixture differs from its original candidate: ", name, call. = FALSE)
    }
  }
  provenance <- bundle$provenance
  if (!identical(names(provenance), c(names(original$provenance),
        "engine_source_binding", "current_source_fingerprints")) ||
      !identical(provenance[names(original$provenance)], original$provenance)) {
    stop("Original Calibration artifact provenance changed.", call. = FALSE)
  }
  binding <- .local_validation_fixture_engine_binding(
    provenance$archived_calibration_source_fingerprints, verify_sources,
    saved = provenance$engine_source_binding)
  if (!identical(binding, provenance$engine_source_binding)) {
    stop("Current engines differ from their sealed original-source binding.", call. = FALSE)
  }
  sources <- provenance$current_source_fingerprints
  .local_validation_fixture_fingerprints(sources, "current Validation source")
  module_path <- normalizePath("R/validation/validation_user_fixture.R", winslash = "/",
                               mustWork = TRUE)
  if (!all(c(binding$path, module_path) %in% sources$path) ||
      !identical(sources$md5[match(binding$path, sources$path)], binding$md5)) {
    stop("Current fixture sources must cover every original engine and this adapter.", call. = FALSE)
  }
  if (verify_sources && (!identical(sources, trial_batch_source_fingerprints(sources$path)) ||
      !identical(bundle$runtime_environment, .batch4_environment()))) {
    stop("Local Validation sources or runtime changed; refusing fixture run/resume.", call. = FALSE)
  }
  invisible(TRUE)
}
