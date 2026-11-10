# Run from the project root. Tiny exact planning and empty-search checks only.
# No random patient data, complete trial, calibration sample or validation is run.

run_aim2_local_calibration_tests <- function() {
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Local Calibration check failed: ", label, call. = FALSE)
  }
  rejects <- function(expr, label) {
    value <- tryCatch({ force(expr); NULL }, error = identity)
    check(inherits(value, "error"), label)
    invisible(value)
  }
  root <- normalizePath(".", winslash = "/", mustWork = TRUE)
  scratch <- tempfile("aim2-local-calibration-test-")
  stopifnot(dir.create(scratch))
  scratch <- normalizePath(scratch, winslash = "/", mustWork = TRUE)
  on.exit(unlink(scratch, recursive = TRUE), add = TRUE)
  on.exit(setwd(root), add = TRUE)

  set.seed(710031L)
  original_rng <- .Random.seed
  original_kind <- RNGkind()
  original_namespaces <- sort(loadedNamespaces())
  source("user/aim2_calibration.R", local = FALSE)
  check(identical(.Random.seed, original_rng) && identical(RNGkind(), original_kind),
        "sourcing the entry preserves caller RNG")
  check(identical(sort(loadedNamespaces()), original_namespaces),
        "sourcing only defines the public interfaces")
  check(all(vapply(c("aim2_calibration_config", "review_aim2_calibration",
                     "prepare_aim2_calibration", "run_aim2_calibration",
                     "read_aim2_calibration"), exists, logical(1), mode = "function")),
        "the public configuration, review, prepare, run and read functions exist")

  default_path <- file.path(scratch, "default-config")
  full <- aim2_calibration_config(default_path, seed = 202611101L)
  check(identical(full$n_S, 70L) && identical(full$r_L, 20L) && identical(full$r_U, 50L) &&
          identical(full$experimental_prior, c(1, 1)) &&
          identical(full$control_prior, c(4.5, 5.5)) && identical(full$n_H, 300L),
        "the flat defaults contain the current Stage 1, prior and historical inputs")
  check(identical(full$M_range, 101:200) && identical(full$eta_grid, (90:99) / 100) &&
          identical(full$theta_U_grid, c(.50, .60, .70, .80)) && full$max_shortlist == 3L &&
          full$null_max == .05 && full$alternative_min == .80 &&
          full$reference_null_max == .10 && full$reference_alternative_min == .80,
        "the explicit M grid, threshold grid and two screening targets are retained")
  check(length(full$M_range) == 100L &&
          length(full$eta_grid) * length(full$theta_U_grid) == 40L &&
          identical(full$manuscript_commit, "3d0b1ae7003dbf4a1f31d1f49696b991903c23bb"),
        "the 40-pair default search records the current Overleaf source")
  check(!file.exists(default_path) && identical(.Random.seed, original_rng),
        "constructing a configuration creates no output and consumes no RNG")
  alias <- aim2_calibration_config(default_path, calibration_seed = 202611101L)
  check(identical(alias, full), "calibration_seed supplies the same prespecified seed")
  rejects(aim2_calibration_config(default_path, seed = 1L, calibration_seed = 2L),
          "ambiguous duplicate seeds are rejected")

  # Install a tripwire after every definition load. Even an accidental execution
  # of an empty-search branch must stop before streams or patients are generated.
  definition_loader <- .aim2_calibration_load
  definition_loader()
  guarded_names <- c("simulate_complete_trial", "simulate_production_trial",
    "generate_stage1_cohort", "generate_stage2_baselines", "make_stage2_reservoir",
    "make_calibration_debug_streams", "make_complete_trial_streams")
  guarded_originals <- setNames(lapply(guarded_names, get, envir = .GlobalEnv), guarded_names)
  calls <- new.env(parent = emptyenv())
  calls$random_execution <- 0L
  guard <- function(...) {
    calls$random_execution <- calls$random_execution + 1L
    stop("Random trial execution is outside this test.", call. = FALSE)
  }
  guarded_loader <- function() {
    definition_loader()
    for (name in guarded_names) assign(name, guard, envir = .GlobalEnv)
    invisible(NULL)
  }
  assign(".aim2_calibration_load", guarded_loader, envir = .GlobalEnv)
  on.exit({
    assign(".aim2_calibration_load", definition_loader, envir = .GlobalEnv)
    for (name in guarded_names) assign(name, guarded_originals[[name]], envir = .GlobalEnv)
  }, add = TRUE)
  guarded_loader()

  raw <- list(n_S = 70L, r_L = 20L, r_U = 50L, p0 = .45, p1 = .60,
    experimental_prior = c(1, 1), control_prior = c(4.5, 5.5),
    M_range = 101:200, eta_grid = (90:99) / 100, theta_U_grid = c(.50, .60, .70, .80),
    max_shortlist = 3L, n_H = 300L, lambda = .50, kappa = .50,
    R_calibration = 5L, B = 50L, B_boot = 100L,
    null_max = .05, alternative_min = .80,
    seed = 202611101L, output_dir = default_path, rng_registry_dir = NULL)
  checked_full <- .aim2_calibration_inputs(full)
  checked_raw <- .aim2_calibration_inputs(raw)
  check(identical(checked_raw, checked_full),
        "a flat raw list and the public constructor resolve to identical inputs")
  check(identical(checked_full$search_config$candidates, 101:200) &&
          identical(checked_full$search_config$theta_U_grid, c(.50, .60, .70, .80)),
        "the downstream search contract receives the full manuscript grids")
  check(!file.exists(default_path) && identical(.Random.seed, original_rng),
        "input checking allocates no output or RNG")

  bad <- full; bad$unused_scientific_input <- .5
  rejects(prepare_aim2_calibration(bad), "unknown outer fields cannot be silently ignored")
  bad <- c(full, list(n_H = 301L))
  rejects(prepare_aim2_calibration(bad), "duplicate outer fields are rejected")
  invalid <- list(
    stage1_size = list(n_S = 0L),
    stage1_gate = list(r_L = 50L, r_U = 20L),
    empty_continuation = list(r_L = 20L, r_U = 21L),
    experimental_prior = list(experimental_prior = c(0, 1)),
    control_prior = list(control_prior = c(4.5, NA_real_)),
    kappa_lower = list(kappa = 0), kappa_upper = list(kappa = 1),
    alpha_lower = list(alpha_star = 0), alpha_upper = list(alpha_star = .5),
    unordered_risks = list(p1 = .45),
    calibration_cap = list(R_calibration = 21L),
    prediction_cap = list(B = 51L), bootstrap_cap = list(B_boot = 101L))
  for (label in names(invalid)) {
    bad <- full
    bad[names(invalid[[label]])] <- invalid[[label]]
    bad$output_dir <- file.path(scratch, paste0("invalid-", label))
    rejects(prepare_aim2_calibration(bad), paste("invalid input stops:", label))
    check(!file.exists(bad$output_dir), paste("invalid input creates no output:", label))
  }
  rejects(prepare_aim2_calibration(full, mode = "formal"),
          "formal execution cannot be enabled by changing the mode label")
  check(!file.exists(default_path) && calls$random_execution == 0L,
        "schema, scientific and budget failures precede all random execution")

  review_cfg <- full
  review_cfg$output_dir <- file.path(scratch, "review-changed-science")
  review_cfg$n_S <- 12L; review_cfg$r_L <- 2L; review_cfg$r_U <- 10L
  review_cfg$n_H <- 30L; review_cfg$control_prior <- c(3.5, 6.5)
  review_cfg$p0 <- .40; review_cfg$p1 <- .65; review_cfg$kappa <- .40
  review <- review_aim2_calibration(review_cfg)
  review_table <- utils::read.csv(file.path(review$output_dir, "configuration.csv"),
                                  colClasses = "character", stringsAsFactors = FALSE)
  value <- function(name) review_table$value[match(name, review_table$parameter)]
  check(identical(value("n_S"), "12") && identical(value("n_H"), "30") &&
          identical(value("control_prior"), "3.5,6.5") && identical(value("kappa"), "0.4"),
        "review accepts and records valid scientific edits to the flat configuration")
  check(identical(sort(list.files(review$output_dir)), c("configuration.csv", "readiness.csv")) &&
          identical(review$ready_for_formal_calibration, FALSE) &&
          identical(review$calibration_trials, 0L) && identical(review$validation_trials, 0L),
        "review saves only its two CSVs and makes no calibration claim")
  rejects(review_aim2_calibration(review_cfg), "review protects an existing output directory")

  # Compare every small-grid PreP value, not just the final selected M. The
  # noninteger control prior exercises the generic Beta-shape implementation.
  tiny <- aim2_calibration_config(file.path(scratch, "empty-search"), seed = 202611102L,
    n_S = 5L, r_L = 1L, r_U = 4L, p0 = .45, p1 = .60,
    experimental_prior = c(1, 1), control_prior = c(4.5, 5.5),
    M_range = 2:3, eta_grid = c(.80, .95), theta_U_grid = c(.35, 1),
    n_H = 4L, R_calibration = 2L, B = 2L, B_boot = 3L,
    reference_null_max = .05, reference_alternative_min = .80)
  tiny_checked <- .aim2_calibration_inputs(tiny)
  runner <- new.env(parent = globalenv())
  sys.source("scripts/package/run_simulation_aim2.R", envir = runner)
  original_probability <- predictive_probability
  optimized <- runner$.aim2_local_candidates(tiny_checked$search_config, engine = globalenv())
  ordinary <- prepare_calibration_candidates(tiny_checked$search_config)
  check(identical(predictive_probability, original_probability),
        "the optimized builder leaves the original predictive kernel unchanged")
  check(identical(optimized$aliases, ordinary$aliases) &&
          identical(optimized$shortlist_ids, ordinary$shortlist_ids) &&
          isTRUE(all.equal(optimized$candidate_table, ordinary$candidate_table, tolerance = 1e-12)),
        "optimized and ordinary preparation agree on aliases, maps and the reference screen")
  for (pair_id in names(optimized$pair_mappings)) {
    map <- optimized$pair_mappings[[pair_id]]
    check(identical(as.integer(map$mapping$x), 2:3) && nrow(map$mapping) == 2L,
          paste("every continuation path is retained:", pair_id))
    check(identical(as.integer(map$mapping$M), as.integer(ordinary$pair_mappings[[pair_id]]$mapping$M)),
          paste("optimized and ordinary complete M vectors agree:", pair_id))
    for (i in seq_along(map$path_results)) {
      path <- map$path_results[[i]]
      direct <- vapply(path$grid$m, function(m) predictive_probability(
        n_S = tiny$n_S, x = map$mapping$x[i], m = m,
        control_prior = tiny$control_prior, eta = map$config$eta,
        experimental_prior = tiny$experimental_prior), numeric(1))
      check(isTRUE(all.equal(path$grid$PreP, direct, tolerance = 1e-12)),
            paste("optimized PreP agrees with the original formula:", pair_id, map$mapping$x[i]))
    }
  }
  check(any(vapply(optimized$candidates, function(candidate) any(candidate$target_rule$mapping$M == 0L),
                   logical(1))), "M=0 continuation paths survive candidate preparation")
  check(!length(optimized$shortlist_ids) && all(!optimized$candidate_table$feasible) &&
          all(grepl("stage1_null_early_positive_exceeds_c0", optimized$candidate_table$reason)),
        "the tiny example is deterministically empty under its strict null target")

  plan_dir <- prepare_aim2_calibration(tiny, mode = "local_debug")
  plan <- readRDS(file.path(plan_dir, "calibration_plan.rds"))
  expected_preparation <- c("calibration_plan.rds", "configuration.csv", "candidate_mappings.csv",
                            "reference_summary.csv", "candidate_aliases.csv")
  check(all(file.exists(file.path(plan_dir, expected_preparation))) &&
          !length(plan$preparation$shortlist_ids) && identical(plan$input$n_H, 4L) &&
          all(vapply(plan$scenarios, function(s) s$n_H == 4L, logical(1))),
        "preparation saves the explicit plan, scenarios and complete reference artifacts")
  mapping_rows <- split(plan$candidate_mappings, plan$candidate_mappings$candidate_id)
  check(all(vapply(mapping_rows, function(map) identical(as.integer(map$x), 2:3), logical(1))) &&
          any(plan$candidate_mappings$M == 0L),
        "the saved user-facing mappings retain all continuation paths and M=0")
  result <- run_aim2_calibration(plan_dir)
  check(identical(result$status, "no_candidate_advanced") && identical(result$test_only, TRUE) &&
          identical(result$mode, "local_debug") && identical(result$calibration_status, "not_calibrated") &&
          identical(result$validation_status, "not_performed"),
        "an empty strict reference screen yields an explicitly test-only empty result")
  check(is.null(result$selected_candidate_id) && is.null(result$selected_mapping) &&
          is.null(result$frozen_design) && result$debug_trials == 0L &&
          result$formal_calibration_trials == 0L && result$formal_validation_trials == 0L,
        "an empty search has no selected ID, map, frozen design or executed trials")
  expected_outputs <- c("calibration_output.rds", "calibration_status.json", "calibration_summary.csv",
                         "candidate_assessments.csv", "ranking.csv")
  check(all(file.exists(file.path(plan_dir, expected_outputs))) &&
          file.exists(file.path(plan_dir, "workflow", "selection.json")),
        "the empty execution still saves all user-facing result and decision artifacts")
  status <- jsonlite::read_json(file.path(plan_dir, "calibration_status.json"))
  check(identical(status$status, "no_candidate_advanced") && is.null(status$selected_candidate_id) &&
          identical(status$test_only, TRUE) && status$debug_trials == 0,
        "the JSON decision preserves an absent winner as null")
  check(identical(read_aim2_calibration(plan_dir), result),
        "the read interface returns the exact saved user-facing result")
  rejects(run_aim2_calibration(plan_dir), "execution protects an existing workflow without explicit resume")

  # A saved input edit must fail its outer-plan integrity check before any
  # execution is considered. Restore the exact original object after the probe.
  plan_file <- file.path(plan_dir, "calibration_plan.rds")
  original_plan <- readRDS(plan_file)
  changed_plan <- original_plan
  changed_plan$input$R_calibration <- changed_plan$input$R_calibration + 1L
  saveRDS(changed_plan, plan_file, version = 3L)
  budget_error <- tryCatch({
    rejects(run_aim2_calibration(plan_dir, resume = TRUE),
            "a mutated saved outer-plan budget cannot be executed")
  }, finally = saveRDS(original_plan, plan_file, version = 3L))
  check(grepl("Calibration plan, sources or runtime changed", conditionMessage(budget_error), fixed = TRUE) &&
          identical(readRDS(plan_file), original_plan) &&
          identical(read_aim2_calibration(plan_dir), result) && calls$random_execution == 0L,
        "budget mutation is rejected before execution and the original plan/result are preserved")

  # Use another genuinely valid empty workflow to distinguish exact plan binding
  # from a generic corrupt-file or invalid-signature rejection.
  other_tiny <- tiny
  other_tiny$output_dir <- file.path(scratch, "other-empty-search")
  other_tiny$seed <- tiny$seed + 1L
  other_dir <- prepare_aim2_calibration(other_tiny, mode = "local_debug")
  other_result <- run_aim2_calibration(other_dir)
  workflow_file <- file.path(plan_dir, "workflow", "search_spec.rds")
  original_workflow <- readRDS(workflow_file)
  foreign_workflow <- readRDS(file.path(other_dir, "workflow", "search_spec.rds"))
  check(identical(other_result$status, "no_candidate_advanced") && other_result$debug_trials == 0L &&
          isTRUE(.validate_hybrid_calibration_debug(foreign_workflow)) &&
          identical(foreign_workflow$source_fingerprints, original_workflow$source_fingerprints) &&
          foreign_workflow$master_seed != original_workflow$master_seed,
        "the foreign workflow is valid under the same source files and a different seed")
  saveRDS(foreign_workflow, workflow_file, version = 3L)
  workflow_error <- tryCatch({
    rejects(run_aim2_calibration(plan_dir, resume = TRUE),
            "resume rejects a valid workflow belonging to another outer plan")
  }, finally = saveRDS(original_workflow, workflow_file, version = 3L))
  check(grepl("different Calibration plan", conditionMessage(workflow_error), fixed = TRUE) &&
          identical(readRDS(workflow_file), original_workflow) &&
          identical(read_aim2_calibration(plan_dir), result) && calls$random_execution == 0L,
        "exact workflow binding rejects the foreign search and preserves the original files")

  # Registry membership is part of the saved plan, including newly registered
  # nonempty files. An empty schedule reserves nothing and must be ignored.
  registry_dir <- file.path(scratch, "registered-rng")
  stopifnot(dir.create(registry_dir))
  registry_tiny <- tiny
  registry_tiny$output_dir <- file.path(scratch, "registry-membership-search")
  registry_tiny$rng_registry_dir <- registry_dir
  registry_tiny$seed <- tiny$seed + 2L
  registry_plan_dir <- prepare_aim2_calibration(registry_tiny, mode = "local_debug")
  registry_file <- file.path(registry_dir, "rng_schedule.csv")
  utils::write.csv(data.frame(rng_state = character()), registry_file, row.names = FALSE)
  registry_plan <- .aim2_calibration_plan(registry_plan_dir)
  check(!registry_file %in% registry_plan$prior_rng_sources$path,
        "a new zero-row RNG schedule does not change registered stream membership")
  utils::write.csv(data.frame(rng_state = "unit-test-registered-state", stringsAsFactors = FALSE),
                   registry_file, row.names = FALSE)
  registry_error <- rejects(run_aim2_calibration(registry_plan_dir),
                            "a newly registered nonempty RNG schedule invalidates execution")
  check(grepl("Registered RNG schedules changed after preparation", conditionMessage(registry_error),
              fixed = TRUE) && !dir.exists(file.path(registry_plan_dir, "workflow")) &&
          !file.exists(file.path(registry_plan_dir, "calibration_output.rds")) &&
          calls$random_execution == 0L,
        "registry membership drift is rejected before workflow creation or random execution")

  check(calls$random_execution == 0L && identical(.Random.seed, original_rng) &&
          identical(RNGkind(), original_kind) && identical(getwd(), root),
        "all checks complete without random execution or changes to caller RNG and working directory")
  cat("PASS: local Calibration checks:", checks,
      "; tiny exact planning and empty-search execution only; zero random trials.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) run_aim2_local_calibration_tests()
