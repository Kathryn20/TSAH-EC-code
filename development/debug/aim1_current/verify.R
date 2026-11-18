# Check saved packet invariants only; no random-number use or patient generation.
verify_aim1_debug_packet <- function(value, plan) {
  ns <- asNamespace("tsahec")
  packet <- value$shared_packet
  methods <- plan$spec$methods
  results <- value$method_results
  checks <- list()
  add <- function(name, ok) { checks[[name]] <<- isTRUE(ok) }
  add("debug_qualification", value$test_only && value$validation_status == "not_performed" &&
    all(value$method_records$test_only) && all(value$method_records$M_source == "supplied_debug"))
  add("current_dimensions_and_bounds", packet$config$n_S == 70L && packet$config$x == 42L &&
    packet$config$M == 155L && packet$config$n_H == 300L && packet$config$r_L == 20L && packet$config$r_U == 50L)
  add("shared_baseline_sizes", nrow(packet$data$stage1) == 70L &&
    nrow(packet$data$historical) == 300L && nrow(packet$data$trial_candidates) == 310L)
  add("baseline_and_conduct_outcome_blind", all(vapply(packet$data[c("stage1", "historical", "trial_candidates")],
    function(x) !"Y" %in% names(x), logical(1))) && all(vapply(results, function(x)
      !"Y" %in% names(x$implementation$trial) && !"Y" %in% names(x$implementation$locked_ec), logical(1))))
  bank <- packet$support_plan$planning_bank
  add("one_shared_Normal_prediction_bank", bank$requested_B == 1000L && bank$reference_size == 155L &&
    identical(bank$predictive_scores, packet$matching_plan$predictive_scores))
  add("support_planning_only_identical_forecast", identical(results$support$plan$draws,
    results$planning_only$plan$draws) && identical(results$support$plan$n_cc_plan, results$planning_only$plan$n_cc_plan))
  add("support_planning_only_initial_labels", identical(results$support$implementation$allocation$initial,
    results$planning_only$implementation$allocation$initial))
  add("immutable_E_target_and_CC_bounds", all(value$method_records$n_e_final == 155L) &&
    all(value$method_records$n_cc_final >= 16L & value$method_records$n_cc_final <= 155L) &&
    results$rct_only$implementation$operation$n_cc_final == 155L)
  add("planning_only_initial_CC_commitment", identical(results$planning_only$plan$n_cc_plan,
    as.integer(sum(results$planning_only$outcomes$trial$arm == "CC"))))
  add("locked_ids_retained_in_analysis", all(vapply(results, function(x)
    identical(x$implementation$locked_ec$id, x$analysis$locked_ids), logical(1))))
  add("first_simultaneous_checkpoint", all(vapply(c("support", "matching"), function(method) {
    a <- results[[method]]$implementation$allocation
    first <- which(cumsum(a$full == "E") >= a$threshold_e & cumsum(a$full == "CC") >= a$threshold_cc)[1L]
    identical(as.integer(first), as.integer(a$trigger_index))
  }, logical(1))))
  add("95pct_CI_and_nominal_test", all(value$method_records$ci_level == .95) && packet$config$alpha_star == .05)
  add("bootstrap_budget_and_indices", all(vapply(results, function(x) {
    a <- x$analysis
    rows <- a$bootstrap[a$bootstrap$branch == a$analysis_branch, , drop = FALSE]
    length(a$bootstrap_indices[[a$analysis_branch]]) == nrow(rows) &&
      (!a$ci_available || (nrow(rows) == 1000L && all(rows$valid)))
  }, logical(1))))
  pairings <- do.call(rbind, lapply(methods, function(method) {
    z <- results[[method]]$outcomes$pairing
    z$method <- method
    z
  }))
  keys <- split(seq_len(nrow(pairings)), pairings$outcome_key)
  paired <- do.call(rbind, lapply(names(keys), function(key) {
    z <- pairings[keys[[key]], , drop = FALSE]
    data.frame(outcome_key = key, methods = paste(z$method, collapse = "|"),
      n_methods = nrow(z), probability_identical = length(unique(z$response_probability)) == 1L,
      uniform_identical = length(unique(z$uniform)) == 1L, Y_identical = length(unique(z$Y)) == 1L)
  }))
  add("ID_arm_outcome_pairing", all(paired$probability_identical & paired$uniform_identical & paired$Y_identical))
  root <- value$audit_path
  manifest <- utils::read.csv(file.path(root, "artifact_manifest.csv"), stringsAsFactors = FALSE)
  actual <- sort(setdiff(list.files(root, recursive = TRUE), "artifact_manifest.csv"))
  add("complete_artifact_manifest", identical(sort(manifest$file), actual) &&
    identical(manifest$md5, unname(tools::md5sum(file.path(root, manifest$file)))))
  table <- data.frame(check = names(checks), passed = unlist(checks, use.names = FALSE))
  list(checks = table, pairing = paired, all_passed = all(table$passed))
}
