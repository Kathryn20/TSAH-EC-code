# Finite, predeclared implementation and cost pilots only.
# Source: manuscript 3862145 Section 7.3 and Supplement S2; the budgets below
# are the user's smaller Batch 4 implementation budgets, not manuscript
# calibration/validation budgets or its R=100 workflow profile.

# Purpose: build one test-only mapping and two fixed DGP scenarios once.
# Input: master seed. Output: separated workflow/runtime sealed batch specs and
# preparation elapsed seconds. No data are generated and no rules are ranked.
prepare_batch4_pilots <- function(master_seed = 20261026L) {
  started <- proc.time()[["elapsed"]]
  input <- build_complete_trial_debug_inputs(seed = master_seed, B = 50L,
                                             B_boot = 100L, scenario_id = "H1")
  scenarios <- list(H0 = prepare_simulation_scenario("H0", n_H = 230L), H1 = input$scenario_spec)
  source_files <- sort(unique(c(tsah_source_files("all"),
    "examples/run_small_workflow_pilot.R", "examples/run_runtime_pilot.R",
    "scripts/run/run_batch4_pilots.R")))
  workflow <- prepare_trial_batch(input$target_rule, input$design_spec, scenarios,
    phase = "workflow", profiles = data.frame(profile_id = "workflow", R = 20L,
      B = 50L, B_boot = 100L, stringsAsFactors = FALSE), master_seed = master_seed,
    representative_tasks = c("workflow__H0__workflow__00001",
                             "workflow__H1__workflow__00001"), source_files = source_files)
  runtime <- prepare_trial_batch(input$target_rule, input$design_spec, scenarios,
    phase = "runtime", profiles = data.frame(
      profile_id = c("b20_boot20", "b50_boot100", "b100_boot100"), R = 5L,
      B = c(20L, 50L, 100L), B_boot = c(20L, 100L, 100L),
      stringsAsFactors = FALSE), master_seed = master_seed, source_files = source_files)
  list(workflow = workflow, runtime = runtime,
    preparation_elapsed_sec = proc.time()[["elapsed"]] - started,
    qualification = input$qualification,
    interpretation = "Small implementation and runtime pilots only; one M140 test mapping, not calibrated.")
}

# Purpose: persist reviewable summary tables separately from local checkpoints.
# Input: a batch result and its existing output directory. Output: summary CSVs,
# compact JSON and environment. No trial is rerun or omitted by this writer.
write_pilot_summary <- function(result) {
  tables <- summarize_trial_records(result$records)
  runtime <- summarize_pilot_runtime(result$timings, result$records)
  for (name in names(tables)) {
    utils::write.csv(tables[[name]], file.path(result$output_dir,
      paste0("summary_", name, ".csv")), row.names = FALSE, na = "NA")
  }
  utils::write.csv(runtime, file.path(result$output_dir, "runtime_summary.csv"),
                   row.names = FALSE, na = "NA")
  jsonlite::write_json(list(summary = tables, runtime = runtime,
    qualification = "test_only_single_candidate_not_calibrated",
    bootstrap_timing = "final_analysis includes bootstrap; not separately instrumented",
    timing_warmup = "No trial discarded. First execution retained; timings include its call overhead.",
    paired_runtime_profiles_are_not_independent_replicates = TRUE,
    calibration_run = FALSE, independent_validation_run = FALSE,
    formal_simulation_run = FALSE), file.path(result$output_dir, "pilot_summary.json"),
    pretty = TRUE, auto_unbox = TRUE, na = "null", null = "null", digits = 16)
  writeLines(capture.output(sessionInfo()), file.path(result$output_dir, "session_info.txt"))
  invisible(list(tables = tables, runtime = runtime))
}
