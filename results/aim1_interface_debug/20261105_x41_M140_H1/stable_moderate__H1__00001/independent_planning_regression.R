# Replay only the saved packet's 100 Normal predictions through the unchanged
# installed tsahec 0.1.0 planner. No new patients, Stage 2 conduct or bootstrap.
args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 1L)
root <- args[[1L]]
old_library <- normalizePath("results/package_smoke/20261103_local01/library", mustWork = TRUE)
.libPaths(unique(c(normalizePath(".prototype-lib", mustWork = TRUE), old_library, .libPaths())))
ns <- asNamespace("tsahec")
old_planner <- get("plan_ec_information", ns)
stopifnot(!"capture_bank" %in% names(formals(old_planner)),
  as.character(packageVersion("tsahec")) == "0.1.0")
packet_file <- file.path(root, "shared_packet.rds")
input_md5 <- tools::md5sum(packet_file)
packet <- readRDS(packet_file)
expected <- packet$support_plan[setdiff(names(packet$support_plan), "planning_bank")]
had_seed <- exists(".Random.seed", .GlobalEnv, inherits = FALSE)
if (had_seed) caller_rng <- get(".Random.seed", .GlobalEnv)
started <- proc.time()[["elapsed"]]
actual <- old_planner(packet$data$stage1, packet$data$historical, packet$config,
  packet$streams$shared$planning_prediction, audit = NULL)
seconds <- proc.time()[["elapsed"]] - started
checks <- c(
  unchanged_installed_planner_has_no_capture_argument = !"capture_bank" %in% names(formals(old_planner)),
  exact_result_field_names = identical(names(actual), names(expected)),
  full_planning_values_zero_tolerance = isTRUE(all.equal(actual, expected, tolerance = 0)),
  all_100_prediction_draw_records_exact = identical(actual$draws, expected$draws),
  all_draw_EC_ID_lists_exact = identical(actual$draw_ids, expected$draw_ids),
  planning_ESS_exact = identical(actual$planning_ess, expected$planning_ess),
  recruitment_credit_exact = identical(actual$ec_credit, expected$ec_credit),
  initial_CC_exact = identical(actual$n_cc_plan, expected$n_cc_plan),
  support_radius_exact = identical(actual$score_radius, expected$score_radius),
  source_coefficients_exact = identical(actual$fit$model$coefficients, expected$fit$model$coefficients),
  source_standardization_exact = identical(actual$fit$center, expected$fit$center) &&
    identical(actual$fit$scale, expected$fit$scale),
  input_unchanged = identical(tools::md5sum(packet_file), input_md5),
  caller_RNG_unchanged = if (had_seed) identical(get(".Random.seed", .GlobalEnv), caller_rng) else
    !exists(".Random.seed", .GlobalEnv, inherits = FALSE)
)
evidence <- list(purpose = "unchanged_installed_planning_kernel_regression", test_only = TRUE,
  checks = checks, installed_package = find.package("tsahec"),
  package_version = as.character(packageVersion("tsahec")),
  dependencies = vapply(c("brglm2", "detectseparation", "jsonlite"),
    function(p) as.character(packageVersion(p)), character(1)),
  installed_planner_source = system.file("source", "prototype_ec.R", package = "tsahec"),
  installed_planner_source_md5 = unname(tools::md5sum(
    system.file("source", "prototype_ec.R", package = "tsahec"))),
  input_md5 = input_md5, prediction_draws_replayed = 100L,
  new_baseline_packets = 0L, new_patients = 0L, stage2_executions = 0L,
  bootstrap_executions = 0L, elapsed_seconds = seconds, old_planning_result = actual,
  saved_captured_planning_result_without_bank = expected)
write.csv(data.frame(check = names(checks), passed = unname(checks)),
  file.path(root, "independent_planning_regression.csv"), row.names = FALSE)
saveRDS(evidence, file.path(root, "independent_planning_regression.rds"), version = 3L)
cat("Installed planning regression:", sum(checks), "/", length(checks), "PASS;",
  seconds, "seconds; 100 prediction draws replayed, 0 patients/Stage2/bootstrap\n")
if (!all(checks)) print(checks[!checks])
stopifnot(all(checks))
