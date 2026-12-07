# Pure current/legacy profile checks. Scenario truth uses deterministic numerical
# integration only; no patients, RNG schedules, reservoirs, trials or searches.
run_manuscript_formal_profile_tests <- function() {
  source("R/load_calibration.R", local = FALSE)
  source("user/aim2_calibration.R", local = FALSE)
  had_seed <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  seed_before <- if (had_seed) get(".Random.seed", envir = .GlobalEnv) else NULL
  kind_before <- RNGkind()
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Manuscript profile check failed: ", label, call. = FALSE)
  }
  rejects <- function(expr, label) {
    check(inherits(tryCatch(force(expr), error = identity), "error"), label)
  }
  guarded_names <- c("generate_stage1_cohort", "generate_stage2_baselines",
    ".prototype_draw_baselines", "make_stage2_reservoir", "make_complete_trial_streams",
    "make_production_component_streams", "simulate_complete_trial",
    "fit_prototype_source", "bootstrap_prototype_ate", "prepare_hybrid_calibration")
  original <- setNames(lapply(guarded_names, get, envir = .GlobalEnv), guarded_names)
  guarded_calls <- 0L
  for (name in guarded_names) assign(name, function(...) {
    guarded_calls <<- guarded_calls + 1L
    stop("A pure profile check cannot execute patients, fitting or a workflow.")
  }, envir = .GlobalEnv)
  on.exit(for (name in guarded_names) assign(name, original[[name]], envir = .GlobalEnv), add = TRUE)

  current <- design_reference_parameters()
  legacy <- design_reference_parameters("legacy_20261026")
  check(identical(current$manuscript_commit, "477eec39a34b0099c05dc3c0a0e1c1dd83cebe76") &&
          current$n_S == 70L && current$r_L == 20L && current$r_U == 50L && current$n_H == 300L,
        "the current source and Stage 1/history settings match the revised manuscript")
  check(identical(current$candidates, 155:200) &&
          identical(current$eta_range, (90:99)/100) &&
          identical(current$theta_U_range, c(.50,.60,.70,.80)) &&
          identical(current$experimental_prior, c(1,1)) &&
          identical(current$control_prior, c(4.5,5.5)),
        "the current complete search grid and priors match the revised manuscript")
  check(length(current$eta_range)*length(current$theta_U_range) == 40L &&
          current$x_for_aim1 == 42L && is.null(current$eta) &&
          is.null(current$theta_U) && is.null(current$M) &&
          identical(current$calibration_status, "not_performed") &&
          identical(current$validation_status, "not_performed"),
        "a reference profile describes 40 pairs without selecting a rule")
  check(identical(legacy$manuscript_commit, "386214537f8dac33967dbc7576053ab533f0e262") &&
          legacy$n_S == 68L && legacy$r_L == 28L && legacy$r_U == 45L &&
          legacy$n_H == 230L && identical(legacy$control_prior, c(9,11)) &&
          identical(legacy$candidates, 140:200),
        "explicit historical compatibility retains its old configuration")
  check(identical(.production_reference_parameters(current$manuscript_commit), current) &&
          identical(.production_reference_parameters(legacy$manuscript_commit), legacy),
        "production resolves the current and historical sources separately")
  historical_1110 <- design_reference_parameters("manuscript_1110")
  historical_1111 <- design_reference_parameters("manuscript_1111")
  shared_fields <- setdiff(names(current), c("manuscript_commit", "candidates"))
  check(identical(historical_1110$manuscript_commit, "3d0b1ae7003dbf4a1f31d1f49696b991903c23bb") &&
          identical(.production_reference_parameters(historical_1110$manuscript_commit), historical_1110) &&
          identical(historical_1111$manuscript_commit, "a64f4ae8c67f56280ae5b2b19fe07ad02ec7d5bf") &&
          identical(.production_reference_parameters(historical_1111$manuscript_commit), historical_1111) &&
          identical(historical_1110$candidates, 101:200) &&
          identical(historical_1111$candidates, 101:200) &&
          identical(historical_1110[shared_fields], current[shared_fields]) &&
          identical(historical_1111[shared_fields], current[shared_fields]),
        "historical 1110 and 1111 profiles retain their original grids and provenance")
  rejects(design_reference_parameters("unknown"), "unknown reference profiles stop")
  rejects(.production_reference_parameters("unknown"), "unknown manuscript sources stop")
  rejects(.production_reference_parameters(NULL), "a missing manuscript source stops")

  input <- aim2_calibration_config(tempfile("unused-config-only-"), seed = 1L)
  check(identical(input$manuscript_commit, current$manuscript_commit) &&
          identical(input$M_range, current$candidates) &&
          identical(input$eta_grid, current$eta_range) &&
          identical(input$theta_U_grid, current$theta_U_range) &&
          identical(input$n_S, current$n_S) && identical(input$n_H, current$n_H) &&
          identical(input$r_L, current$r_L) && identical(input$r_U, current$r_U) &&
          identical(input$control_prior, current$control_prior) && !file.exists(input$output_dir),
        "the local Calibration constructor and current reference agree without planning")

  search_config <- function(ref) .calibration_search_config(list(
    n_S=ref$n_S, r_L=ref$r_L, r_U=ref$r_U,
    experimental_prior=ref$experimental_prior, control_prior=ref$control_prior,
    theta_L=ref$theta_L, eta_grid=ref$eta_range, theta_U_grid=ref$theta_U_range,
    candidates=ref$candidates, p0=.45, p1=.60, alpha_star=.05,
    c0=.05, c1=.80, reference_c0=.10, reference_c1=.80,
    max_shortlist=3L, grid_scope="manuscript_grid", manuscript_commit=ref$manuscript_commit))
  formal_budget <- list(R=2000L, B=1000L, B_boot=1000L)
  current_search <- search_config(current)
  legacy_search <- search_config(legacy)
  check(isTRUE(.production_formal_search_config(current_search,formal_budget)),
        "the complete current search specification passes its pure formal guard")
  check(isTRUE(.production_formal_search_config(legacy_search,formal_budget)),
        "the explicit historical search specification retains formal compatibility")
  check(isTRUE(.production_formal_search_config(search_config(historical_1111), formal_budget)),
        "the old 1111 search is accepted with its original provenance")
  grid_changes <- list(candidates=101:200, theta_U_grid=c(.50,.80),
    eta_grid=(90:98)/100, control_prior=c(9,11), grid_scope="debug_subgrid",
    c0=.10, c1=.75, reference_c0=.05, max_shortlist=2L)
  for (name in names(grid_changes)) {
    altered <- current_search; altered[[name]] <- grid_changes[[name]]
    rejects(.production_formal_search_config(altered,formal_budget),
            paste("a changed formal search field is rejected:",name))
  }
  mixed_search <- current_search; mixed_search$manuscript_commit <- legacy$manuscript_commit
  rejects(.production_formal_search_config(mixed_search,formal_budget),
          "current numerical fields cannot be relabelled with historical provenance")
  mixed_search$manuscript_commit <- historical_1111$manuscript_commit
  rejects(.production_formal_search_config(mixed_search,formal_budget),
          "the new grid cannot be relabelled with the old 1111 provenance")
  for (name in names(formal_budget)) {
    altered <- formal_budget; altered[[name]] <- 100L
    rejects(.production_formal_search_config(current_search,altered),
            paste("a reduced formal numerical budget is rejected:",name))
  }
  validation_budget <- formal_budget; validation_budget$R <- 4000L
  rejects(.production_formal_search_config(current_search,validation_budget),
          "the calibration guard rejects a validation-sized budget")

  scenarios <- function(n_H, p0 = .45, p1 = .60, lambda = .50,
                        beta_X = c(.02,.12,-.15,-.02,.28,-.08)) {
    setNames(lapply(c("H0","H1"), function(id) prepare_simulation_scenario(id,
      n_H = n_H, lambda = lambda, p0 = p0, p1 = p1, beta_X = beta_X)), c("H0","H1"))
  }
  design <- function(ref) list(manuscript_commit=ref$manuscript_commit,
    kappa=.50, rho_min=.10, alpha_star=.05, xi=.50,
    source_model="six_main_effects", cc_cap_rule="M")
  current_scenarios <- scenarios(300L)
  legacy_scenarios <- scenarios(230L)
  check(isTRUE(.production_primary_downstream_profile(design(current),current_scenarios)),
        "the current profile accepts exactly its current primary scenarios")
  check(isTRUE(.production_primary_downstream_profile(design(legacy),legacy_scenarios)),
        "the historical profile accepts its historical primary scenarios")
  rejects(.production_primary_downstream_profile(design(current),legacy_scenarios),
          "a current source cannot use historical pool size230")
  rejects(.production_primary_downstream_profile(design(legacy),current_scenarios),
          "a historical source cannot use current pool size300")
  changes <- list(kappa=.30, rho_min=.20, alpha_star=.025, xi=.25,
                  source_model="oracle", cc_cap_rule="unbounded")
  for (name in names(changes)) {
    altered <- design(current); altered[[name]] <- changes[[name]]
    rejects(.production_primary_downstream_profile(altered,current_scenarios),
            paste("altered frozen downstream setting stops:",name))
  }
  altered <- design(current); altered$manuscript_commit <- "unknown"
  rejects(.production_primary_downstream_profile(altered,current_scenarios),
          "an unknown source cannot qualify by matching numerical fields")
  rejects(.production_primary_downstream_profile(design(current),unname(current_scenarios)),
          "reference scenario names are required")
  swapped <- current_scenarios[c("H1","H0")]; names(swapped) <- c("H0","H1")
  rejects(.production_primary_downstream_profile(design(current),swapped),
          "H0/H1 labels cannot be swapped over otherwise valid scenario objects")
  rejects(.production_primary_downstream_profile(design(current),scenarios(300L,.40,.65)),
          "valid but different marginal reference risks are rejected")
  rejects(.production_primary_downstream_profile(design(current),scenarios(300L,lambda=.80)),
          "the formal primary overlap remains lambda=.50")
  rejects(.production_primary_downstream_profile(design(current),
            scenarios(300L,beta_X=c(.03,.12,-.15,-.02,.28,-.08))),
          "different prognostic coefficients do not share a frozen primary profile")
  check(guarded_calls == 0L && identical(RNGkind(),kind_before) &&
          identical(exists(".Random.seed",envir=.GlobalEnv,inherits=FALSE),had_seed) &&
          (!had_seed || identical(get(".Random.seed",envir=.GlobalEnv),seed_before)),
        "all profile checks preserve caller RNG and execute no guarded workflow")
  cat("PASS: manuscript formal profile checks:", checks,
      "; deterministic scenario specifications only, zero patients/trials/bootstrap/search.\n")
  invisible(checks)
}

if (sys.nframe() == 0L) run_manuscript_formal_profile_tests()
