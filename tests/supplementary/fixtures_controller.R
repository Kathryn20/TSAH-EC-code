# Pure controller metadata and two saved aggregate debug rows.
# Derived read-only from 20261118_pair02; no patient-level rows or new draws.
# These explicit unit fixtures cannot qualify through the public R4000 loader.
supplementary_controller_fixture <-
list(plan = structure(list(schema = "tsah_aim1_plan_v1", spec = list(
    n_S = 70L, x = 42L, M = 155L, n_H = 300L, scenario_ids = c("H0", 
    "H1"), settings = list(moderate = list(lambda = 0.5, baseline_profile = "stable")), 
    methods = c("support", "matching", "planning_only", "rct_only"
    ), R = 1L, B = 1000L, B_boot = 1000L, master_seed = 2026111817L, 
    manuscript_commit = "477eec39a34b0099c05dc3c0a0e1c1dd83cebe76", 
    output_dir = "/UNIT_NOT_A_REAL_RUN", M_source = "supplied_debug", 
    kappa = 0.5, rho_min = 0.1, xi = 0.5, alpha_star = 0.05, 
    p0 = 0.45, p1 = 0.6, prior_rng_schedule_files = character(0), 
    plan_name = "aim1_current_debug"), tasks = structure(list(), names = character(0), row.names = integer(0), class = "data.frame"), 
    truths = list(H0 = list(beta0 = -0.289397751969559, betaT = 0, 
        beta_X = c(0.02, 0.12, -0.15, -0.02, 0.28, -0.08), p0 = 0.45, 
        p1 = 0.45, tau = 0, achieved = c(control = 0.450000000000048, 
        experimental = 0.450000000000048), calibration = "enumerate_8_binary_combinations_and_normal_integration"), 
        H1 = list(beta0 = -0.289397751969559, betaT = 0.608317230258894, 
            beta_X = c(0.02, 0.12, -0.15, -0.02, 0.28, -0.08), 
            p0 = 0.45, p1 = 0.6, tau = 0.15, achieved = c(control = 0.450000000000048, 
            experimental = 0.6), calibration = "enumerate_8_binary_combinations_and_normal_integration")), 
    streams = list(), rng_schedule = structure(list(), names = character(0), row.names = integer(0), class = "data.frame"), 
    source = list(), runtime = list(unit_test = TRUE), test_only = TRUE, 
    M_source = "supplied_debug", calibration_status = "not_calibrated", 
    validation_status = "not_performed", x_source = "supplied_fixed_input", 
    plan_id = "unit_metadata_plan", signature = "UNIT_METADATA_NOT_A_VALID_FORMAL_SIGNATURE", 
    unit_test = TRUE), class = "tsah_aim1_plan"), rows = structure(list(
    plan_id = c("aim1_current_debug-f84f232ce2ca8e9f", "aim1_current_debug-f84f232ce2ca8e9f"
    ), task_id = c("moderate__H0__00001", "moderate__H1__00001"
    ), packet_id = c("packet-2940a1faea7444ce", "packet-6b945ba83d8137c7"
    ), setting_id = c("moderate", "moderate"), conduct_id = c(NA, 
    NA), scenario_id = c("H0", "H1"), replicate_id = c(1L, 1L
    ), lambda = c(0.5, 0.5), baseline_profile = c("stable", "stable"
    ), sensitivity = c(NA, NA), method = c("support", "support"
    ), manuscript_commit = c("477eec39a34b0099c05dc3c0a0e1c1dd83cebe76", 
    "477eec39a34b0099c05dc3c0a0e1c1dd83cebe76"), n_S = c(70L, 
    70L), x = c(42L, 42L), M = c(155L, 155L), n_H = c(300L, 300L
    ), B = c(1000L, 1000L), B_boot = c(1000L, 1000L), alpha_star = c(0.05, 
    0.05), run_type = c("aim1_fixed_input_debug", "aim1_fixed_input_debug"
    ), test_only = c(TRUE, TRUE), M_source = c("supplied_debug", 
    "supplied_debug"), calibration_status = c("not_calibrated", 
    "not_calibrated"), validation_status = c("not_performed", 
    "not_performed"), validation_id = c(NA, NA), frozen_design_id = c(NA, 
    NA), calibration_id = c(NA, NA), rule_id = c(NA, NA), execution_status = c("completed", 
    "completed"), runtime_seconds = c(13.201, 13.113), audit_path = c(NA_character_, 
    NA_character_), audit_hash = c(NA_character_, NA_character_
    ), planning_applicable = c(TRUE, TRUE), planning_status = c("available", 
    "available"), planning_reason = c(NA, NA), planning_ess = c(107.620728777973, 
    121.281284890335), planning_ec_credit = c(107.620728777973, 
    121.281284890335), n_cc_plan = c(48L, 34L), initial_e_allocation_pct = c(76.3546798029557, 
    82.010582010582), prediction_draws_requested = c(1000L, 1000L
    ), prediction_draws_generated = c(1000L, 1000L), prediction_ess_available = c(1000L, 
    1000L), checkpoint_applicable = c(TRUE, TRUE), checkpoint_index = c(103L, 
    96L), threshold_e = c(78L, 78L), threshold_cc = c(24L, 17L
    ), n_e_op = c(79L, 79L), n_cc_op = c(24L, 17L), overshoot_e = c(1L, 
    1L), overshoot_cc = c(0L, 0L), lock_stage = c("operational_checkpoint", 
    "operational_checkpoint"), lock_index = c(103L, 96L), n_e_lock = c(79L, 
    79L), n_cc_lock = c(24L, 17L), n_screened_ec = c(149L, 133L
    ), n_locked_ec = c(149L, 133L), ec_eligible = c(TRUE, TRUE
    ), lock_status = c("available", "available"), ess_lock = c(121.320826656508, 
    111.686963434922), lock_ec_credit = c(121.320826656508, 111.686963434922
    ), operational_applicable = c(TRUE, TRUE), operational_status = c("available", 
    "available"), ess_op = c(121.320826656508, 111.686963434922
    ), operational_ec_credit = c(121.320826656508, 111.686963434922
    ), delta_ess = c(13.7000978785349, -9.59432145541244), delta_ess_evaluable = c(TRUE, 
    TRUE), ess_below_plan = c(FALSE, TRUE), recruitment_evaluable = c(TRUE, 
    TRUE), n_cc_required = c(34L, 44L), n_cc_target_final = c(48L, 
    44L), n_e_final = c(155L, 155L), n_cc_final = c(48L, 44L), 
    N2 = c(203L, 199L), topup_applicable = c(TRUE, TRUE), topup_occurred = c(FALSE, 
    TRUE), topup_count = c(0L, 10L), remaining_cc_at_lock = c(24L, 
    27L), saved_n_vs_rct = c(107L, 111L), saving_pct_vs_rct = c(34.5161290322581, 
    35.8064516129032), true_p_e = c(0.45, 0.6), true_p_c = c(0.45, 
    0.45), true_ate = c(0, 0.15), ate = c(-0.0114953670850415, 
    0.152767357160933), estimate_available = c(TRUE, TRUE), estimation_error = c(-0.0114953670850415, 
    0.00276735716093285), se = c(0.0536475247263345, 0.0558470945324218
    ), se_available = c(TRUE, TRUE), ci_lower = c(-0.116642583408379, 
    0.0433090632361824), ci_upper = c(0.093651849238296, 0.262225651085683
    ), ci_level = c(0.95, 0.95), ci_available = c(TRUE, TRUE), 
    ci_covers_truth = c(TRUE, TRUE), ci90_lower = c(-0.0997376927081215, 
    0.0609070611645771), ci90_upper = c(0.0767469585380385, 0.244627653157289
    ), ci90_covers_truth = c(TRUE, TRUE), p_one_sided = c(0.584834011574286, 
    0.00311468089100147), phi2 = 0:1, decision_known = c(TRUE, 
    TRUE), decision_state = c("known_non_rejection", "known_positive"
    ), analysis_branch = c("hybrid", "hybrid"), analysis_status = c("hybrid", 
    "hybrid"), final_ec_ess = c(140.490600596117, 116.726761048215
    ), final_ec_ess_status = c("used_hybrid", "used_hybrid"), 
    final_cc_only = c(FALSE, FALSE), final_fallback_used = c(FALSE, 
    FALSE), fallback_reason = c(NA_character_, NA_character_), 
    hybrid_boot_attempted = c(1000L, 1000L), hybrid_boot_valid = c(1000L, 
    1000L), cc_boot_attempted = c(0L, 0L), cc_boot_valid = c(0L, 
    0L), data_or_software_error = c(FALSE, FALSE), unresolved = c(FALSE, 
    FALSE), unit_test = c(TRUE, TRUE)), row.names = c(NA, -2L
), class = "data.frame"))
