# New scheduling/compatibility wrapper tests: mock kernel only, no MC trial.
source("R/load_calibration.R", local = FALSE)

run_production_runtime_tests <- function() {
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Production-runtime test failed: ", label)
  }
  fails <- function(expr) inherits(tryCatch({force(expr); NULL}, error = identity), "error")
  set.seed(71820L); before <- .Random.seed; kind <- RNGkind()
  a <- make_production_component_streams(20261029L, 2L, "calibration")
  b <- make_production_component_streams(20261029L, 3L, "calibration")
  v <- make_production_component_streams(20261029L, 2L, "validation")
  check(identical(before, .Random.seed) && identical(kind, RNGkind()), "scheduler preserves caller RNG")
  check(nrow(a$schedule) == 44L && !anyDuplicated(a$schedule$rng_state), "all eleven components/H0/H1 allocated")
  check(identical(a$streams$H0, b$streams$H0[1:2]) &&
        identical(a$streams$H1, b$streams$H1[1:2]), "R-independent prefix")
  check(!any(a$schedule$rng_state %in% v$schedule$rng_state), "calibration and validation phase separation")
  check(fails(make_production_component_streams(20261029L, 1L, "calibration", a$schedule$rng_state)), "registered overlap rejected")
  check(identical(.production_prior_states(character()), character()), "empty registry is character vector")
  check(fails(.production_budget(list(R=5L,B=50L,B_boot=100L), TRUE)), "debug budget not formal")
  check(identical(.production_budget(list(R=2000L,B=1000L,B_boot=1000L), TRUE),
                  list(R=2000L,B=1000L,B_boot=1000L)), "explicit formal calibration profile")
  check(fails(.production_budget(list(R=5L,B=1000L,B_boot=1000L), TRUE, "validation")), "small validation cannot be formal")
  old <- readRDS("results/batch5_debug/20261026_batch5/search_spec.rds")
  source_files <- c(.validation_engine_source_paths(), "R/simulation/production_runtime.R")
  search <- prepare_hybrid_calibration(old$preparation, old$base_design_spec, old$scenarios,
    budget=list(R=1L,B=50L,B_boot=100L), master_seed=20261029L,
    calibration_id="unit_runtime", mode="calibration_handoff_debug",
    source_files=source_files, prior_rng_schedule_files=character(), unit_test=TRUE)
  check(isTRUE(.validate_production_calibration_search(search)), "sealed debug search verifies")
  check(length(search$batches) == 3L && all(vapply(search$batches,
    function(z) nrow(z$tasks)==2L, logical(1))), "all shortlisted requested slots retained")
  batch <- search$batches[[1L]]
  check(all(batch$tasks$calibration_id == "unit_runtime") &&
    identical(batch$production_context$budget, search$budget), "execution context binds identity and budget")
  changed <- search; changed$budget$R <- 2L
  check(fails(.validate_production_calibration_search(changed)), "changed search fails integrity")
  changed <- search
  changed$batches[[1L]]$design_spec$kappa <- .4
  changed$batches[[1L]]$batch_signature <- .simulation_signature(changed$batches[[1L]][
    setdiff(names(changed$batches[[1L]]),"batch_signature")])
  changed$integrity_signature <- .simulation_signature(changed[setdiff(names(changed),"integrity_signature")])
  check(fails(.validate_production_calibration_search(changed)), "re-signed wrong downstream batch rejected")
  check(fails(.production_require_source_coverage(trial_batch_source_fingerprints(.validation_engine_source_paths()))),
    "engine-only source manifest cannot certify production orchestration")
  check(fails(prepare_hybrid_calibration(old$preparation, old$base_design_spec, old$scenarios,
    budget=list(R=2000L,B=1000L,B_boot=1000L), master_seed=1L,
    calibration_id="unit_formal_rejected", mode="formal_calibration",
    source_files=source_files, prior_rng_schedule_files=character())), "formal profile rejects saved subgrid")
  check(fails(run_hybrid_calibration(search, tempfile())), "public calibration dispatcher rejects unit plan")

  # Mock the unchanged kernel: this checks the production dispatch contract, not
  # a response-generating model. No patient or outcome generation occurs here.
  kernel <- simulate_complete_trial; calls <- 0L
  on.exit(assign("simulate_complete_trial", kernel, envir=.GlobalEnv), add=TRUE)
  mock <- function(target_rule, design_spec, scenario_spec, run_spec, failure_dir,
                     component_streams, stage2_reservoir) {
    calls <<- calls+1L
    list(streams=component_streams, test_mode=FALSE, run_status="completed",
      record=list(stage1_generation="conditional_Bernoulli_given_generated_baselines",
        test_only=TRUE, run_type=run_spec$mode, phi_pos=0L))
  }
  assign("simulate_complete_trial", mock, envir=.GlobalEnv)
  context <- batch$production_context[setdiff(names(batch$production_context),
      c("streams","rng_schedule","shared_reservoirs"))]
  context$execution_context_signature <- .simulation_signature(batch$production_context)
  run <- list(B=50L,B_boot=100L,task_id=batch$tasks$task_id[1L],
    batch_phase="calibration_handoff_debug",production_execution_context=context)
  output <- simulate_production_trial(batch$target_rule,batch$design_spec,batch$scenarios$H0,
    run,component_streams=batch$streams$H0[[1L]],
    stage2_reservoir=batch$production_context$shared_reservoirs$H0[[1L]])
  check(calls==1L && identical(output$kernel_record$run_type,"single_complete_trial_debug"), "same kernel invoked once, legacy metadata retained")
  check(isTRUE(output$kernel_record$test_only) && isTRUE(output$record$test_only), "debug provenance cannot become formal")
  check(identical(output$record$execution_context_signature,.simulation_signature(batch$production_context)), "outer record binds complete sealed context")
  check(identical(output$record$kernel_record_signature,.simulation_signature(output$kernel_record)), "unmodified kernel record is independently hashable")
  bad <- run; bad$B <- 51L
  check(fails(simulate_production_trial(batch$target_rule,batch$design_spec,batch$scenarios$H0,
    bad,component_streams=batch$streams$H0[[1L]],
    stage2_reservoir=batch$production_context$shared_reservoirs$H0[[1L]])), "budget mismatch rejected before kernel")
  check(calls==1L, "invalid request made no further kernel call")
  assign("simulate_complete_trial", kernel, envir=.GlobalEnv)
  cat("Production-runtime checks passed:",checks,"; real complete-trial calls: 0.\n")
  invisible(checks)
}
if (sys.nframe()==0L) run_production_runtime_tests()
