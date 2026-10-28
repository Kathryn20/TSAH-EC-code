# Independent interface/math guards. No actual Stage 2 or bootstrap bank is run.
source("R/load_fixed_input_prototype.R", local = FALSE)
source("R/load_simulation_pilots.R", local = FALSE)

run_pilot8_interface_tests <- function() {
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Pilot8 independent-interface check failed: ", label, call. = FALSE)
  }
  rejects <- function(expr) inherits(tryCatch({force(expr); NULL}, error = identity), "error")
  original_names <- c("fit_prototype_source", "prototype_source_scores", "source_odds_weights",
    "plan_ec_information", "analyze_stage2", "bootstrap_prototype_ate",
    "implement_stage2", "run_fixed_input_replicate")
  originals <- setNames(lapply(original_names, get, envir = .GlobalEnv), original_names)
  source("R/load_precision_pilot.R", local = FALSE)
  for (name in original_names) {
    now <- get(name, envir = .GlobalEnv)
    check(identical(body(originals[[name]]), body(now)) &&
      identical(formals(originals[[name]]), formals(now)) &&
      identical(environment(originals[[name]]), environment(now)),
      paste("pilot loader does not replace original working function", name))
  }
  for (name in c("prepare_calibration_candidates", "run_hybrid_calibration_debug",
      "run_hybrid_calibration", "run_independent_validation", "select_hybrid_rule")) {
    check(!exists(name, mode = "function"), paste("pilot loader excludes", name))
  }
  check(!any(c("force", "override", "selected_candidate_id") %in%
    names(formals(run_precision_pilot))), "pilot entry has no winner/qualification override")

  # Direct joint-density calculation, independent of the oracle implementation.
  x <- data.frame(id = paste0("det_",1:5), X1=c(0,1,0,1,1), X2=c(0,1,1,0,1),
    X3=c(1,0,1,0,1), X4=c(-5,-4.9,-5.1,-5,-4.99),
    X5=c(0,.3,1.2,-1.5,3), X6=c(0,.6,2,-.2,4))
  log_joint <- function(d,shift) {
    stats::dbinom(d$X1,1,.15,log=TRUE) +
      stats::dbinom(d$X2,1,if(shift).2 else .5,log=TRUE) +
      stats::dbinom(d$X3,1,if(shift).8 else .5,log=TRUE) +
      stats::dnorm(d$X4,-5,.1,log=TRUE) +
      stats::dnorm(d$X5,if(shift)1 else 0,if(shift).5 else .25,log=TRUE) +
      stats::dnorm(d$X6,if(shift)2 else 0,if(shift).5 else .25,log=TRUE)
  }
  ft <- log_joint(x,FALSE); fs <- log_joint(x,TRUE)
  for (lambda in c(0,.5,1)) {
    # On these finite test points, this ordinary density sum is numerically safe
    # and intentionally differs from the implementation's log-sum-exp route.
    expected <- ft-log(lambda*exp(ft)+(1-lambda)*exp(fs))
    result <- oracle_population_density_ratio(x,lambda,68L,230L)
    check(isTRUE(all.equal(result$log_ratio,expected,tolerance=1e-12)),
      paste("oracle agrees with independent joint mixture at lambda",lambda))
    if (lambda>0) check(all(result$ratio<=1/lambda+1e-12),paste("population ratio bound",lambda))
    check(isTRUE(all.equal(result$source_logit,result$log_ratio+log(68/230),tolerance=1e-12)),
      paste("unscreened source-prior offset",lambda))
  }
  one <- oracle_population_density_ratio(x,1,68L,230L)
  check(all(one$ratio==1) && all(one$log_ratio==0), "aligned population has exact unit ratio")
  changed <- x; changed$hist_component <- rep(c("shifted","trial_aligned"),length.out=nrow(x))
  changed$Y <- c(1,0,0,1,1); changed$arm <- rep("E",nrow(x))
  check(identical(oracle_population_density_ratio(x,.5)$log_ratio,
                  oracle_population_density_ratio(changed,.5)$log_ratio),
        "Y, arm and generated component metadata do not enter oracle")
  a <- oracle_population_density_ratio(x,.5,68L,230L)
  b <- oracle_population_density_ratio(x,.5,136L,230L)
  check(isTRUE(all.equal(b$source_logit-a$source_logit,rep(log(2),nrow(x)),tolerance=1e-12)),
        "doubling source prior changes only constant logit offset")

  previous <- readRDS("results/batch5_debug/20261026_batch5/search_spec.rds")
  rule <- previous$preparation$candidates[[1L]]$target_rule
  design <- previous$base_design_spec; design$planning_config <- rule$config
  design$source_model <- "oracle_population_density_ratio"
  check(rejects(validate_complete_trial_inputs(rule,design,previous$scenarios$H0,
    list(seed=1L,B=50L,B_boot=100L,mode="single_complete_trial_debug",test_only=TRUE))),
    "oracle pilot cannot enter ordinary complete-trial Source PS specification")

  # Preparing the experiment may allocate streams, but must not create patients,
  # run Stage 2, produce outcomes, or execute any actual bootstrap bank.
  traps <- intersect(c(".prototype_draw_baselines", "generate_prototype_data",
    "generate_stage2_baselines", "make_stage2_reservoir", "run_fixed_input_replicate",
    "simulate_complete_trial", "bootstrap_prototype_ate"), ls(.GlobalEnv))
  saved <- setNames(lapply(traps,get,envir=.GlobalEnv),traps)
  on.exit(for(name in names(saved)) assign(name,saved[[name]],envir=.GlobalEnv),add=TRUE)
  calls <- 0L
  trap <- function(...) { calls <<- calls+1L; stop("Unexpected patient/trial/bootstrap execution in plan-only test") }
  for(name in names(saved)) assign(name,trap,envir=.GlobalEnv)
  set.seed(831274L); state <- .Random.seed; kind <- RNGkind()
  plan <- prepare_precision_pilot()
  check(identical(plan$schema,"tsah_precision_pilot_plan_v1") &&
    identical(plan$mode,"working_oracle_precision_pilot"), "dedicated pilot plan and mode")
  check(nrow(plan$tasks)==39L && !anyDuplicated(plan$tasks$task_id), "predeclared 39 atomic tasks")
  check(calls==0L, "plan preparation executes no patient, Stage 2 or bootstrap call")
  check(identical(state,.Random.seed) && identical(kind,RNGkind()), "plan allocation preserves caller RNG")
  for(name in names(saved)) assign(name,saved[[name]],envir=.GlobalEnv)
  cat("Pilot8 independent-interface checks passed:",checks,"; actual Stage2/bootstrap calls: 0.\n")
  invisible(checks)
}

if(sys.nframe()==0L) run_pilot8_interface_tests()
