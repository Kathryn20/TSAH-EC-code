# Synthetic metadata/record tests. No trial, patient or bootstrap draws.
source("R/load_aim1.R")
source("R/load_validation.R")
source("user/simulation_aim1.R")

test_aim1_validated_handoff <- function() {
  scratch <- tempfile("aim1-handoff-")
  dir.create(scratch)
  on.exit(unlink(scratch, recursive = TRUE))
  expect_error <- function(expr, pattern) {
    error <- tryCatch({ force(expr); NULL }, error = identity)
    stopifnot(inherits(error, "error"), grepl(pattern, conditionMessage(error), fixed = TRUE))
  }
  expect_error(.aim1_read_validated_handoff(scratch), "completion artifacts are missing")
  ref <- design_reference_parameters()
  workflow <- file.path(normalizePath(scratch), "workflow")
  dir.create(file.path(workflow, "trials", "trials"), recursive = TRUE)
  paths <- file.path(workflow, c("validation_plan.rds", "frozen_design.rds", "calibration_evidence.rds",
    "classification.json", "validation_status.json", "trials/batch_spec.rds", "trials/checkpoint.rds"))
  R <- 80L
  tasks <- expand.grid(replicate_id = seq_len(R), scenario_id = c("H0", "H1"),
    KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE)
  tasks$task_id <- sprintf("synthetic-%03d", seq_len(nrow(tasks)))
  tasks$phase <- "validation"
  tasks$profile_id <- "formal_validation"
  tasks$rule_id <- "synthetic-rule"
  tasks$validation_id <- "synthetic-validation"
  tasks$frozen_design_id <- "synthetic-design"
  plan <- list(output_dir = workflow, master_seed = 49L,
    budget = list(R = R, B = 1000L, B_boot = 1000L),
    calibration_id = "synthetic-calibration", validation_id = "synthetic-validation",
    frozen_design_id = "synthetic-design", validation_plan_signature = "synthetic-plan",
    evidence_signature = "synthetic-evidence", calibration_rng_states = "synthetic-calibration-state",
    rng_schedule = data.frame(rng_state = "synthetic-validation-state"),
    calibration_evidence = list(search_spec = list(master_seed = 48L)),
    frozen_bundle = list(manuscript_commit = ref$manuscript_commit,
      target_rule = list(rule_id = "synthetic-rule", config = ref[c("n_S", "r_L", "r_U")],
        mapping = data.frame(x = 21:49, M = c(0L, rep(155L, 28L))))),
    source_fingerprints = data.frame(path = "synthetic-path", md5 = "synthetic-source"),
    batch = list(tasks = tasks, batch_signature = "synthetic-batch", calibration_status = "calibrated",
      production_context = list(test_only = FALSE, purpose = "validation"),
      streams = list(H0 = lapply(seq_len(R), identity), H1 = lapply(seq_len(R), identity))))
  plan$batch$streams <- lapply(plan$batch$streams, setNames, as.character(seq_len(R)))
  write_fixture <- function(H1_positive = TRUE) {
    for (i in c(1L:3L, 6L)) saveRDS(list(plan, plan$frozen_bundle, plan$calibration_evidence,
      NULL, NULL, plan$batch)[[i]], paths[[i]])
    records <- .batch4_blank_records(plan$batch)
    checkpoints <- file.path(workflow, "trials", "trials", paste0(tasks$task_id, ".rds"))
    context_signature <- .simulation_signature(plan$batch$production_context)
    for (i in seq_len(nrow(tasks))) {
      task <- tasks[i, , drop = FALSE]
      is_alt <- task$scenario_id == "H1"
      positive <- as.integer(is_alt && H1_positive)
      starts <- positive == 1L && task$replicate_id <= 5L
      early <- positive == 1L && !starts
      zero <- !is_alt && task$replicate_id == R
      path <- if (starts) "stage2_completed" else if (early) "stage1_early_positive" else if (zero) {
        "continuation_M0"
      } else "stage1_futility"
      x <- if (starts) 42L else if (early) ref$r_U else if (zero) 21L else ref$r_L
      m <- if (starts) 155L else if (zero) 0L else NA_integer_
      n_e <- if (starts) m else 0L
      n_cc <- if (starts) 60L else 0L
      kernel <- list(path = path, x = x, M = m, n_s = ref$n_S, n_e = n_e, n_cc = n_cc,
        n_cc_final = n_cc, n_new = ref$n_S + n_e + n_cc, phi2 = if (starts) 1L else NA_integer_,
        phi_pos = positive, stage1_positive = as.integer(early), stage2_positive = as.integer(starts),
        stage2_started = starts, ci_available = FALSE, true_ate = if (is_alt) .15 else 0,
        stage1_generation = "conditional_Bernoulli_given_generated_baselines",
        test_only = TRUE, test_mode = FALSE, not_calibrated = TRUE,
        calibration_status = "not_calibrated", validation_status = "not_performed")
      execution <- list(schema = "tsah_production_trial_execution_v1", task_id = task$task_id,
        test_only = FALSE, purpose = "validation", mode = "formal_validation",
        source_fingerprints = plan$source_fingerprints, context_signature = context_signature,
        kernel_record_signature = .simulation_signature(kernel))
      execution$integrity_signature <- .simulation_signature(execution)
      record <- kernel
      record$test_only <- FALSE
      record$not_calibrated <- FALSE
      record$calibration_status <- "calibrated"
      record$execution_origin <- "production_runtime_fresh_trial"
      record$execution_context_signature <- context_signature
      record$kernel_record_signature <- execution$kernel_record_signature
      record$kernel_run_type <- "single_complete_trial_debug"
      # The engine assigns task identity from the sealed task table, not record fields.
      record$rule_id <- task$rule_id
      saveRDS(list(task_id = task$task_id, batch_signature = plan$batch$batch_signature,
        streams = plan$batch$streams[[task$scenario_id]][[as.character(task$replicate_id)]],
        status = "completed", record = record, production_execution = execution,
        kernel_record = kernel), checkpoints[[i]])
      records <- .batch4_put_record(records, i, record, "completed")
    }
    manifest <- list(schema = "tsah_ec_pilot_checkpoint_v1", status = "completed",
      batch_signature = plan$batch$batch_signature, records = records,
      checkpoint_hashes = setNames(unname(tools::md5sum(checkpoints)), tasks$task_id))
    saveRDS(manifest, paths[[7L]])
    assessment <- .assess_independent_validation(records, plan, execution_complete = TRUE)
    .production_validation_json(assessment, paths[[4L]])
    .production_validation_json(assessment[setdiff(names(assessment), c("summary_tables", "CP_bounds", "counts"))],
      paths[[5L]])
    manifest
  }
  manifest <- write_fixture()
  # The real authority rejects the synthetic plan; isolated tests mock only the
  # upstream sealed-plan authority and map lookup to exercise downstream contracts.
  expect_error(.aim1_read_validated_handoff(scratch), "Invalid, debug-only or changed")
  scope <- new.env(parent = globalenv())
  scope$.validate_independent_validation_plan <- function(plan, verify_sources) stopifnot(verify_sources)
  scope$query_target_size <- function(rule, x, ...) {
    stopifnot(rule$rule_id == "synthetic-rule", x == 42L)
    list(M = 155L)
  }
  reader <- .aim1_read_validated_handoff
  environment(reader) <- scope
  handoff <- reader(scratch)
  stopifnot(handoff$receipt$classification == "passing", handoff$receipt$M == 155L,
    handoff$receipt$counts$H0$r == 0L, handoff$receipt$counts$H1$r == R,
    length(handoff$prior_states) == 2L)
  changed <- manifest
  changed$records$x[[1L]] <- changed$records$x[[1L]] + 1
  saveRDS(changed, paths[[7L]])
  expect_error(reader(scratch), "disagrees with its production checkpoint")
  saveRDS(manifest, paths[[7L]])
  status <- jsonlite::read_json(paths[[5L]], simplifyVector = TRUE)
  status$classification <- "failing"
  .production_validation_json(status, paths[[5L]])
  expect_error(reader(scratch), "classification, bounds or artifact identity changed")
  invisible(write_fixture(H1_positive = FALSE))
  expect_error(reader(scratch), "recomputed result: failing")
  invisible(write_fixture())
  good_handoff <- reader(scratch)
  scope$query_target_size <- function(...) list(M = 0L)
  expect_error(reader(scratch), "M(42)=0")

  input <- aim1_validated_config(scratch, file.path(scratch, "aim1"), 51L)
  spec <- .aim1_spec(.aim1_validated_spec(input, good_handoff$receipt))
  stopifnot(spec$n_S == 70L, spec$x == 42L, spec$n_H == 300L, spec$M == 155L,
    spec$R == 2000L, spec$B == 1000L, spec$B_boot == 1000L,
    identical(names(spec$settings), c("high", "moderate", "low")))
  input$M <- 140L
  expect_error(.aim1_validated_spec(input, good_handoff$receipt), "original Validation directory")
  input$M <- NULL
  input$R <- 1L
  expect_error(.aim1_spec(.aim1_validated_spec(input, good_handoff$receipt)), "R=2000")
  input$R <- 2000L
  input$master_seed <- 49L
  scope$.aim1_read_validated_handoff <- function(...) good_handoff
  prepare <- prepare_aim1_plan
  environment(prepare) <- scope
  expect_error(prepare(input), "distinct from formal Calibration and Validation")
  input$master_seed <- 51L
  input$sensitivity <- "mild_baseline_shift"
  input$scenario_ids <- "H1"
  frozen <- prepare(input)
  stopifnot(!frozen$test_only, frozen$M_source == "validated_aim2",
    frozen$validation_status == "passing", nrow(frozen$tasks) == 2000L,
    identical(frozen$spec$methods, c("support", "planning_only")),
    identical(frozen$validation_handoff, good_handoff$receipt))
  validate <- validate_aim1_plan
  environment(validate) <- scope
  stopifnot(validate(frozen))
  changed <- frozen
  changed$spec$M <- 154L
  changed$signature <- .target_rule_md5(unclass(changed)[setdiff(names(changed), "signature")])
  expect_error(validate(changed), "disagrees with its qualified Validation handoff")
  status <- .aim1_user_status(frozen)
  stopifnot(all(status$expected_methods == "support|planning_only"), all(status$M == 155L),
    all(status$validation_id == "synthetic-validation"), all(status$status == "not_started"))
}

test_aim1_validated_handoff()
cat("PASS: Aim 1 formal Validation handoff, CP replay, checkpoint integrity, lookup, qualification and RNG isolation (synthetic records only).\n")
