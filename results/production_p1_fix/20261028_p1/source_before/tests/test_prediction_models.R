# Tests use saved Batch 8/9 banks for deterministic replay; no patients or Stage 2.
source("R/load_prediction_pilot.R",local=FALSE)

run_prediction_model_tests <- function(root="results/batch9_pilot/20261027_batch9") {
  checks <- 0L
  check <- function(value,label) {
    checks <<- checks+1L
    if(!isTRUE(value))stop("Prediction-model test failed: ",label,call.=FALSE)
  }
  fails <- function(expr) inherits(tryCatch({force(expr);NULL},error=identity),"error")
  plan <- readRDS(file.path(root,"plan.rds")); cfg <- plan$config
  functions <- c("plan_ec_information","fit_prototype_source","prototype_source_scores",
                 "source_odds_weights","prototype_support_indices","prototype_summarize_ess")
  original <- lapply(functions,get)
  before_kind <- RNGkind(); set.seed(671872L); before <- .Random.seed
  record_paths <- list.files(file.path(root,"banks"),pattern="\\.rds$",full.names=TRUE)
  if (!length(record_paths)) record_paths <- list.files(root,pattern="\\.rds$",recursive=TRUE,full.names=TRUE)
  banks <- lapply(record_paths,function(path) {
    x <- readRDS(path)
    if(is.list(x)&&!is.null(x$value)&&!is.null(x$value$prediction_method))x$value else NULL
  })
  banks <- Filter(Negate(is.null),banks)
  check(length(banks)==36L,"all 36 actual bank records available for tests")
  check(length(plan$frozen_providers)==4L,"four frozen providers")
  # This is a replay audit of actual pilot draws, not independent Monte Carlo.
  for(bank in banks) {
    check(length(bank$predictive_scores)==250L,"all requested score vectors retained")
    check(all(lengths(bank$predictive_scores)==cfg$M),"future cohort length remains M")
    check(length(bank$draw_ids)==250L&&nrow(bank$draws)==250L,"draw slots never discarded")
    prefix <- prediction_plan_prefix(bank,cfg,50L)
    check(identical(prefix$predictive_scores,bank$predictive_scores[1:50]),"score prefix exact")
    check(identical(prefix$predictive_indices,bank$predictive_indices[1:50]),"index prefix exact")
    check(identical(prefix$predictive_weights,bank$predictive_weights[1:50]),"probability prefix exact")
    check(identical(prefix$draw_ids,bank$draw_ids[1:50]),"pool IDs prefix exact")
    independent_ess <- as.numeric(quantile(bank$draws$ess[1:50],cfg$xi,type=7,names=FALSE))
    check(identical(prefix$planning_ess,independent_ess),"ESS prefix independent quantile")
    check(prefix$n_cc_plan==max(ceiling(cfg$rho_min*cfg$M),ceiling(cfg$M-independent_ess)),"CC target independent arithmetic")
    check(fails(prediction_plan_prefix(bank,cfg,251L)),"cannot extend bank")
    changed <- cfg; changed$rho_min <- .2
    check(fails(prediction_plan_prefix(bank,changed,50L)),"cannot change prefix planning rule")
    frozen <- Filter(function(f)identical(f$signature,bank$frozen_provider_signature),plan$frozen_providers)[[1L]]
    check(identical(bank$score_radius,frozen$radius),"provider-specific fixed radius")
    for(b in c(1L,50L,100L,250L)) {
      reference <- bank$predictive_scores[[b]]
      selected <- prototype_support_indices(reference,frozen$z_history,frozen$radius)
      check(identical(frozen$historical$id[selected],bank$draw_ids[[b]]),"independent screening replay")
      w <- bank$draw_weights[[b]]
      check(w$available&&abs(w$ess-bank$draws$ess[b])<1e-11,"saved weights ESS matches record")
      if(bank$prediction_method!="normal") {
        probabilities <- bank$predictive_weights[[b]]
        check(length(probabilities)==cfg$n_S&&all(probabilities>=0)&&abs(sum(probabilities)-1)<1e-14,"valid empirical or shared Dirichlet probabilities")
        check(identical(reference,frozen$z_trial[bank$predictive_indices[[b]]]),"indices identify every sampled score including duplicates")
        check(anyDuplicated(bank$predictive_indices[[b]])>0,"M>nS repeated observations retained")
        replay <- with_prototype_rng(bank$predictive_rng_states[[b]]$before,{
          gamma <- if(bank$prediction_method=="bayesian_bootstrap")rgamma(cfg$n_S,shape=1) else numeric()
          probs <- if(bank$prediction_method=="empirical")rep(1/cfg$n_S,cfg$n_S) else gamma/sum(gamma)
          indices <- sample.int(cfg$n_S,cfg$M,replace=TRUE,prob=probs)
          list(gamma=gamma,probs=probs,index=indices,after=.Random.seed)
        })
        check(identical(replay$index,bank$predictive_indices[[b]])&&identical(replay$probs,probabilities),"one shared distribution reproduces complete cohort")
        check(identical(replay$after,bank$predictive_rng_states[[b]]$after),"captured RNG suffix exact")
        if(bank$prediction_method=="bayesian_bootstrap") {
          check(identical(replay$gamma,bank$predictive_innovations[[b]]$dirichlet_gamma)&&
            bank$predictive_innovations[[b]]$distribution_draws_per_cohort==1L,"one shared Dirichlet vector per draw")
        } else check(identical(probabilities,rep(1/cfg$n_S,cfg$n_S)),"equal-weight empirical model")
      }
    }
  }
  # Source count/offset and mathematical boundaries use fixed saved X, no DGP.
  frozen <- plan$frozen_providers[["packet01__oracle_population_density_ratio"]]
  x <- frozen$stage1
  r <- oracle_population_density_ratio(x,.5,cfg$n_S,cfg$n_H)
  check(all(r$log_ratio<=log(2))&&all(r$source_logit<=log(2)+log(cfg$n_S/cfg$n_H)),"oracle upper bounds")
  check(max(abs(r$source_logit-r$log_ratio-log(cfg$n_S/cfg$n_H)))<1e-14,"source prior offset")
  check(all(oracle_population_density_ratio(x,1)$ratio==1),"lambda one ratio identity")
  zero <- oracle_population_density_ratio(x,0)
  check(!anyNA(zero$log_ratio),"lambda zero finite log-domain computation")
  tail <- x; tail$X5 <- 1000; tail$X6 <- -1000
  check(all(is.finite(oracle_population_density_ratio(tail,.5)$log_ratio)),"tail log-density remains defined")
  augmented <- frozen$stage1; augmented$Y <- 1L; augmented$hist_component <- "changed"
  blind <- prediction_freeze_provider(augmented,frozen$historical,cfg,frozen$provider,fit=frozen$fit)
  check(identical(blind,frozen),"Y and component labels do not affect frozen prediction provider")
  altered <- frozen; altered$radius <- altered$radius+1
  check(fails(.prediction_validate_provider(altered,frozen$stage1,frozen$historical,cfg,frozen$provider)),"provider signature detects altered radius")
  changed <- cfg; changed$M <- cfg$M-1L; changed$n_cc_cap <- changed$M
  check(fails(.prediction_validate_provider(frozen,frozen$stage1,frozen$historical,changed,frozen$provider)),"provider cannot silently change M")
  # Historical Normal regressions replay original saved streams, not new draws.
  old_root <- "results/batch8_pilot/20261027_batch8"
  old_plan <- readRDS(file.path(old_root,"plan.rds"))
  for (p in c("packet01","packet02")) for(provider in c("working","oracle_population_density_ratio")) {
    f <- plan$frozen_providers[[paste(p,provider,sep="__")]]
    old <- readRDS(file.path(old_root,"source_banks",paste0(p,"__",provider,"__prediction01.rds")))$value
    old_cfg <- old_plan$config; old_cfg$B <- 4L
    stream <- old_plan$components[[paste0(p,"__prediction01")]]
    replay <- prediction_plan_bank(f$stage1,f$historical,old_cfg,stream,provider,"normal",f)
    check(identical(replay$draws,old$draws[1:4,,drop=FALSE]),"Normal draw arithmetic and RNG agree with historical bank")
    check(identical(replay$draw_ids,old$draw_ids[1:4])&&identical(replay$predictive_scores,old$predictive_scores[1:4]),"Normal membership and captured scores agree with historical bank")
    check(identical(replay$draw_weights,old$draw_weights[1:4]),"Normal truncation/weights/ESS unchanged")
    if(provider=="oracle_population_density_ratio") {
      u <- log(1/old_cfg$lambda)+log(nrow(f$stage1)/nrow(f$historical))
      n <- length(f$z_trial); s <- sd(f$z_trial); center <- mean(f$z_trial)
      analytic <- pt((u-center)/(s*sqrt(1+1/n)),df=n-1,lower.tail=FALSE)
      # Integrate out sigma² after integrating mu analytically, independently
      # checking the marginal t identity without adding Monte Carlo draws.
      integrated <- integrate(function(v)pnorm(u,center,s*sqrt((n-1)/v)*sqrt(1+1/n),
        lower.tail=FALSE)*dchisq(v,df=n-1),lower=0,upper=Inf,rel.tol=1e-9)$value
      check(abs(analytic-integrated)<1e-8,"marginal Student-t tail matches integrated Normal/inverse-chi-square hierarchy")
    }
  }
  # Zero-variance mathematics and Normal fallback stay separately identifiable.
  constant_cfg <- cfg; constant_cfg$lambda <- 1; constant_cfg$B <- 2L
  constant_fit <- frozen$fit; constant_fit$lambda <- 1
  constant <- prediction_freeze_provider(frozen$stage1,frozen$historical,constant_cfg,
    frozen$provider,fit=constant_fit)
  check(var(constant$z_trial)==0&&constant$radius==0,"constant score has exact zero variance/radius without jitter")
  first_bank <- Filter(function(b)b$pilot_method==frozen$provider&&b$prediction_method=="normal",banks)[[1L]]
  state <- first_bank$predictive_rng_states[[1L]]$before
  normal_constant <- prediction_plan_bank(constant$stage1,constant$historical,constant_cfg,state,
    frozen$provider,"normal",constant)
  check(normal_constant$status=="numerical_fallback"&&is.na(normal_constant$planning_ess)&&
    normal_constant$ec_credit==0&&all(normal_constant$draws$state=="not_generated"),"unchanged Normal zero-variance unavailable fallback")
  check(normal_constant$prediction_distribution_state=="point_mass_scores", "mathematical point mass recorded apart from planner state")
  empty <- prediction_freeze_provider(frozen$stage1,frozen$historical[0,,drop=FALSE],cfg,frozen$provider)
  empty_bank <- prediction_plan_bank(empty$stage1,empty$historical,cfg,state,frozen$provider,"empirical",empty)
  check(empty_bank$status=="empty_history"&&empty_bank$planning_ess==0&&empty_bank$ec_credit==0&&
    nrow(empty_bank$draws)==0L,"empty source ESS zero is distinct from unavailable")
  check(identical(original,lapply(functions,get)),"original global engine bindings unchanged")
  check(identical(before,.Random.seed),"bank replay preserves caller RNG state")
  do.call(RNGkind,as.list(before_kind))
  cat("Prediction model checks passed:",checks,"; saved-draw deterministic replays; zero Stage 2/trials.\n")
  invisible(checks)
}

if(sys.nframe()==0L)run_prediction_model_tests()
