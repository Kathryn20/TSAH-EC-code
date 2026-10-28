# Finite density/provider/prefix tests only; zero Stage 2 or complete trials.
source("R/load_fixed_input_prototype.R",local=FALSE)
source("development/pilots/pilot_source_oracle.R",local=FALSE)

run_pilot_source_oracle_tests <- function() {
  checks <- 0L
  check <- function(value,label) {
    checks <<- checks+1L
    if (!isTRUE(value)) stop("Pilot source/oracle test failed: ",label,call.=FALSE)
  }
  fails <- function(expr) inherits(tryCatch({force(expr);NULL},error=identity),"error")
  x <- data.frame(id=paste0("E",1:4),X1=c(0L,1L,0L,1L),X2=c(0L,0L,1L,1L),
    X3=c(0L,1L,0L,1L),X4=c(-5,-4.9,-5.1,-5),X5=c(0,.25,1,-1),X6=c(0,.25,2,-2))
  density <- function(z,shifted=FALSE) {
    stats::dbinom(z$X1,1,.15)*stats::dbinom(z$X2,1,if(shifted).2 else .5)*
      stats::dbinom(z$X3,1,if(shifted).8 else .5)*stats::dnorm(z$X4,-5,.1)*
      stats::dnorm(z$X5,if(shifted)1 else 0,if(shifted).5 else .25)*
      stats::dnorm(z$X6,if(shifted)2 else 0,if(shifted).5 else .25)
  }
  oracle <- oracle_population_density_ratio(x,.5,68L,230L)
  direct <- density(x)/(.5*density(x)+.5*density(x,TRUE))
  check(isTRUE(all.equal(oracle$ratio,direct,tolerance=1e-13)),"joint mixture density ratio matches direct independent calculation")
  check(isTRUE(all.equal(exp(oracle$log_f_trial),density(x),tolerance=1e-13)),"trial joint density")
  check(isTRUE(all.equal(exp(oracle$log_f_shift),density(x,TRUE),tolerance=1e-13)),"shifted joint density")
  check(all(oracle$ratio<=2+1e-14 & oracle$ratio>0),"lambda positive upper bound")
  one <- oracle_population_density_ratio(x,1,68L,230L)
  check(identical(one$ratio,rep(1,nrow(x))) && identical(one$log_ratio,rep(0,nrow(x))),"lambda one ratio identity")
  check(all(one$source_logit==log(68/230)),"lambda one source prior offset constant")
  zero <- oracle_population_density_ratio(x,0)
  check(isTRUE(all.equal(zero$ratio,density(x)/density(x,TRUE),tolerance=1e-13)),"lambda zero pure shifted density")
  check(max(abs(oracle$source_logit-oracle$log_ratio-log(68/230)))<1e-14,"source prior offset")
  check(max(abs(stats::qlogis(oracle$source_prob)-oracle$source_logit))<1e-12,"source probability conversion")
  altered <- x; altered$Y <- c(0,1,0,1); altered$arm <- c("CC","E","CC","E")
  altered$hist_component <- c("shifted","trial_aligned","shifted","trial_aligned")
  check(identical(oracle_population_density_ratio(altered,.5,68,230),oracle),"outcomes arms and latent component labels do not enter oracle")
  altered$Y <- 1-altered$Y; altered$hist_component <- rev(altered$hist_component)
  check(identical(oracle_population_density_ratio(altered,.5,68,230),oracle),"label/outcome permutation invariant")
  tail <- x; tail$X5 <- c(1000,-1000,1e150,-1e150); tail$X6 <- -tail$X5
  tail_ratio <- oracle_population_density_ratio(tail,.5)
  check(!anyNA(tail_ratio$log_ratio) && all(tail_ratio$log_ratio<=log(2)),"log-domain tails avoid undefined density quotient")
  check(any(!tail_ratio$ratio_representable),"underflow is flagged without clipping")
  huge_shared <- x; huge_shared$X4 <- 1e200
  check(isTRUE(all.equal(oracle_population_density_ratio(huge_shared,.5)$ratio,oracle$ratio,tolerance=0)),"shared density cancels even when both full densities underflow")
  check(fails(oracle_population_density_ratio(x,-.1)),"invalid lambda rejected")
  check(fails(oracle_population_density_ratio(x,.5,n_trial=68)),"incomplete prior counts rejected")
  invalid <- x; invalid$X2[1] <- .2
  check(fails(oracle_population_density_ratio(invalid,.5)),"invalid binary baseline rejected")
  check(fails(oracle_population_density_ratio(x,.5,n_trial=0,n_history=230)),"zero source size rejected")
  # The mixture is over joint components; a product of marginal mixtures differs.
  marginal_wrong <- (.5*stats::dbinom(x$X2,1,.5)+.5*stats::dbinom(x$X2,1,.2))*
    (.5*stats::dbinom(x$X3,1,.5)+.5*stats::dbinom(x$X3,1,.8))*
    (.5*stats::dnorm(x$X5,0,.25)+.5*stats::dnorm(x$X5,1,.5))*
    (.5*stats::dnorm(x$X6,0,.25)+.5*stats::dnorm(x$X6,2,.5))
  numerator <- stats::dbinom(x$X2,1,.5)*stats::dbinom(x$X3,1,.5)*
    stats::dnorm(x$X5,0,.25)*stats::dnorm(x$X6,0,.25)
  check(any(abs(numerator/marginal_wrong-oracle$ratio)>.01),"joint mixture is not product of marginal mixtures")

  cfg <- prototype_config(B=7L,B_boot=5L)
  streams <- make_prototype_streams(812231L)
  dat <- generate_prototype_data(cfg,streams)
  original_functions <- lapply(c("plan_ec_information","fit_prototype_source","prototype_source_scores","source_odds_weights"),get)
  set.seed(7981L); before <- .Random.seed; kind <- RNGkind()
  legacy <- plan_ec_information(dat$stage1,dat$historical,cfg,streams$planning_prediction)
  working <- pilot_source_plan_bank(dat$stage1,dat$historical,cfg,streams$planning_prediction,"working")
  check(identical(legacy[setdiff(names(legacy),"fit")],working[setdiff(names(legacy),"fit")]) &&
        identical(legacy$fit$model$coefficients,working$fit$model$coefficients) &&
        identical(legacy$fit$attempts,working$fit$attempts),"working planner exact numerics/draws and fitted coefficients")
  check(identical(before,.Random.seed)&&identical(kind,RNGkind()),"provider diagnostics preserve caller RNG")
  check(identical(original_functions,lapply(c("plan_ec_information","fit_prototype_source","prototype_source_scores","source_odds_weights"),get)),"all original global function bindings unchanged")
  check(length(working$predictive_scores)==7L && all(lengths(working$predictive_scores)==cfg$M),"actual predictive scores retained")
  check(all(vapply(seq_len(7L),function(b) identical(min(working$predictive_scores[[b]]),working$draws$lower[b]) &&
    identical(max(working$predictive_scores[[b]]),working$draws$upper[b]),logical(1))),"reconstructed predictions exactly match original ranges")
  prefix <- pilot_source_plan_prefix(working,cfg,3L)
  smallcfg <- cfg; smallcfg$B <- 3L
  direct_small <- plan_ec_information(dat$stage1,dat$historical,smallcfg,streams$planning_prediction)
  check(identical(prefix$draws,direct_small$draws)&&identical(prefix$draw_ids,direct_small$draw_ids),"nested prefix exactly equals smaller original call")
  check(identical(prefix$planning_ess,direct_small$planning_ess)&&identical(prefix$n_cc_plan,direct_small$n_cc_plan),"prefix original ESS and CC target")
  check("reason" %in% names(prefix)&&is.null(prefix$reason),"available prefix preserves explicit NULL reason field")
  check(identical(prefix$predictive_scores,working$predictive_scores[1:3]),"score prefix exact")
  check(fails(pilot_source_plan_prefix(working,cfg,8L)),"prefix cannot expand bank")
  changedcfg <- cfg; changedcfg$rho_min <- .2
  check(fails(pilot_source_plan_prefix(working,changedcfg,3L)),"prefix cannot change frozen planning rule")
  truth <- pilot_source_plan_bank(dat$stage1,dat$historical,cfg,streams$planning_prediction,"oracle_population_density_ratio")
  check(truth$pilot_method=="oracle_population_density_ratio" && inherits(truth$fit,"pilot_oracle_source_fit"),"oracle isolated provider identified")
  check(identical(working$predictive_rng_states,truth$predictive_rng_states),"working and oracle consume identical paired RNG states")
  check(all(vapply(seq_len(7L),function(b) identical(working$predictive_innovations[[b]]$chi_square,truth$predictive_innovations[[b]]$chi_square),logical(1))),"paired prediction inverse-chi-square base draws")
  check(identical(truth$prediction_model,working$prediction_model),"oracle does not change Normal predictive model")
  check(!any(c("final_oracle","selection_adjusted_ratio") %in% names(truth)),"no final oracle invented")
  for (b in seq_len(7L)) {
    w <- truth$draw_weights[[b]]
    check(w$available && abs(w$ess-truth$draws$ess[b])<1e-12,"stored draw weights reproduce ESS")
  }
  augmented <- dat; augmented$stage1$Y <- 1L; augmented$historical$Y <- 0L
  augmented$historical$hist_component <- rev(augmented$historical$hist_component)
  blind <- pilot_source_plan_bank(augmented$stage1,augmented$historical,cfg,streams$planning_prediction,"oracle_population_density_ratio")
  check(identical(blind$draws,truth$draws)&&identical(blind$draw_ids,truth$draw_ids),"planning strips outcomes and component labels")
  check(identical(blind$draw_weights,truth$draw_weights),"oracle weights outcome/component blind")
  env <- .pilot_oracle_planning_environment()
  fit <- .pilot_oracle_source_fit(dat$stage1,dat$historical,cfg,"unit")
  weights <- env$weights(fit,dat$historical,cfg,"unit")
  multiplied <- fit; multiplied$n_trial <- fit$n_trial*3L
  scaled <- env$weights(multiplied,dat$historical,cfg,"unit")
  check(max(abs(scaled$weights/sum(scaled$weights)-weights$weights/sum(weights$weights)))<1e-14,"source prior scaling preserves normalized truncated weights")
  check(abs(scaled$ess-weights$ess)<1e-10,"source prior scaling preserves truncated Kish ESS")
  eval <- dat$trial_candidates[1:10,]; eval$evaluation_source <- "trial"
  diag <- pilot_source_score_diagnostics(working$fit,eval,.5,nrow(dat$stage1),nrow(dat$historical))
  check(identical(diag$id,eval$id)&&identical(diag$evaluation_source,eval$evaluation_source),"heldout identity/source retained")
  check(max(abs(diag$log_ratio_error-diag$source_logit_error))<1e-14,"same-scale errors remove sample-prior offset")
  unavailable_diag <- pilot_source_score_diagnostics(NULL,eval,.5,nrow(dat$stage1),nrow(dat$historical))
  check(all(unavailable_diag$working_source_status=="unavailable")&&all(is.na(unavailable_diag$log_ratio_error)),"unavailable fit yields explicit unavailable diagnostics")
  cfg_one <- cfg; cfg_one$lambda <- 1
  flat <- pilot_source_plan_bank(dat$stage1,dat$historical,cfg_one,streams$planning_prediction,"oracle_population_density_ratio")
  check(flat$status=="numerical_fallback" && is.na(flat$planning_ess) && flat$ec_credit==0 && flat$n_cc_plan==cfg$M,"constant oracle score uses existing unavailable-variance fallback")
  check(all(flat$draws$state=="not_generated")&&all(lengths(flat$predictive_scores)==0L),"constant score adds no jitter or synthetic draws")
  flatprefix <- pilot_source_plan_prefix(flat,cfg_one,3L)
  check(flatprefix$status=="numerical_fallback"&&is.na(flatprefix$planning_ess)&&flatprefix$ec_credit==0,"unavailable prefix is not empty ESS zero")
  empty <- pilot_source_plan_bank(dat$stage1,dat$historical[0,,drop=FALSE],cfg,streams$planning_prediction,"oracle_population_density_ratio")
  check(empty$status=="empty_history"&&empty$planning_ess==0&&empty$n_cc_plan==cfg$M,"empty history bypasses scores and has ESS zero")
  check(nrow(empty$draws)==0L&&length(empty$predictive_scores)==0L,"empty history generates zero predictive draws")
  check(identical(original_functions,lapply(c("plan_ec_information","fit_prototype_source","prototype_source_scores","source_odds_weights"),get)),"oracle/fallback leave production globals unchanged")
  cat("Pilot source/oracle checks passed:",checks,"; no Stage 2 or complete trial calls.\n")
  invisible(checks)
}

if (sys.nframe()==0L) run_pilot_source_oracle_tests()
