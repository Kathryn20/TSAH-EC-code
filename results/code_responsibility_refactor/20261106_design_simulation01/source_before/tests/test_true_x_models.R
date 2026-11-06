# Pure fixtures and deterministic saved-data replay. No new Monte Carlo bank.
run_true_x_model_tests <- function(root="results/batch9_pilot/20261027_batch9") {
  checks <- 0L
  check <- function(value,label) {
    checks <<- checks+1L
    if(!isTRUE(value))stop("True-X model test failed: ",label,call.=FALSE)
  }
  fails <- function(expr)inherits(tryCatch({force(expr);NULL},error=identity),"error")
  plan <- readRDS(file.path(root,"plan.rds"));cfg <- plan$config;cfg$B <- 3L
  original_functions <- lapply(c("plan_ec_information","prototype_source_scores","source_odds_weights",
    "prototype_support_indices",".prototype_draw_baselines"),get)
  rng_before <- if(exists(".Random.seed",envir=.GlobalEnv,inherits=FALSE))get(".Random.seed",envir=.GlobalEnv) else NULL
  kind_before <- RNGkind()
  frozen <- plan$frozen_providers[["packet01__working"]]
  saved_state <- plan$streams[[1L]]
  # The generator is exercised with a deterministic replacement of its baseline
  # dependency in a LOCAL environment, never by adding unregistered MC samples.
  fixture_draw <- function(n,prefix,shifted) {
    if(any(shifted))stop("True-X requested shifted data.")
    x <- frozen$stage1[rep(seq_len(nrow(frozen$stage1)),length.out=n),,drop=FALSE]
    x$id <- sprintf("%s_%04d",prefix,seq_len(n));rownames(x)<-NULL;x
  }
  fixture_generator <- true_x_generate_bank
  fixture_environment <- new.env(parent=environment(true_x_generate_bank))
  fixture_environment$.prototype_draw_baselines <- fixture_draw
  environment(fixture_generator) <- fixture_environment
  xb <- fixture_generator(cfg,saved_state,"unit_fixture",1L)
  check(length(xb$cohorts)==3L&&all(vapply(xb$cohorts,nrow,integer(1))==140L),"M rows in every fixture cohort")
  check(xb$n_baseline_rows==420L&&all(lengths(lapply(xb$cohorts,`[[`,"id"))==140L),"physical row accounting")
  check(!anyDuplicated(unlist(lapply(xb$cohorts,`[[`,"id"))),"row IDs unique within physical bank")
  check(all(vapply(xb$cohorts,function(x)identical(names(x),c("id",paste0("X",1:6))),logical(1))),"baseline-only boundary")
  check(identical(xb$distribution,list(binary_probability=c(X1=.15,X2=.5,X3=.5),normal_mean=c(X4=-5,X5=0,X6=0),
    normal_sd=c(X4=.1,X5=.25,X6=.25),mutually_independent=TRUE)),"joint trial distribution specification")
  check(!any(grepl("generate_prototype_data|rbinom|rnorm",deparse(body(true_x_generate_bank))))&&
    any(grepl(".prototype_draw_baselines",deparse(body(true_x_generate_bank)),fixed=TRUE)),"reuse baseline helper without full DGP")
  check(!fails(.true_x_validate_bank(xb,cfg)),"complete fixture identity accepted")
  bad <- xb;bad$cohorts[[1]]$X1[1]<-1-bad$cohorts[[1]]$X1[1]
  check(fails(.true_x_validate_bank(bad,cfg)),"changed baseline invalidates signature")
  bad <- xb;bad$cohorts[[1]]$Y<-0L;bad$signature<-.simulation_signature(bad[setdiff(names(bad),"signature")])
  check(fails(.true_x_validate_bank(bad,cfg)),"outcomes forbidden in physical reference bank")
  bad <- xb;bad$cohorts[[1]]$id[1]<-bad$cohorts[[1]]$id[2];bad$signature<-.simulation_signature(bad[setdiff(names(bad),"signature")])
  check(fails(.true_x_validate_bank(bad,cfg)),"duplicate reference IDs rejected")
  bank <- true_x_plan_bank(frozen,cfg,xb)
  check(bank$status=="available"&&identical(bank$fit,frozen$fit),"frozen working fit reused")
  check(identical(bank$score_radius,frozen$radius)&&bank$reference_size==140L,"M and source radius fixed")
  check(identical(bank$planning_config_identity,.pilot_planning_config_identity(cfg)),"scientific rules unchanged")
  check(identical(bank$predictive_scores[[1]],pilot_source_scores(frozen$fit,xb$cohorts[[1]])$logit),"row-aligned fixed-provider scores")
  check(identical(bank$reference_row_ids,lapply(xb$cohorts,`[[`,"id")),"all physical row IDs retained")
  check(identical(bank$predictive_rng_states,xb$rng_states),"score view uses physical bank provenance without RNG")
  check(bank$fit$n_trial==68L&&bank$fit$n_historical==230L,"source counts never replaced by reference size")
  for (b in seq_len(3L)) {
    d <- bank$screening_details[[b]]
    check(identical(which(d$range_mask&d$radius_mask),d$selected_indices),"two screening masks intersect")
    check(identical(bank$draw_ids[[b]],frozen$historical$id[d$selected_indices]),"original-order history IDs")
    w <- bank$draw_weights[[b]]
    ess <- if(length(w$weights))sum(w$weights/max(w$weights))^2/sum((w$weights/max(w$weights))^2) else 0
    check(identical(ess,w$ess)&&identical(ess,bank$draws$ess[b]),"independent scaled Kish ESS")
    outside <- frozen$z_history[d$selected_indices]<min(frozen$z_trial)|frozen$z_history[d$selected_indices]>max(frozen$z_trial)
    check(identical(bank$outside_observed_ids[[b]],w$ids[outside]),"unseen-tail selected IDs recorded")
    check(abs(bank$outside_observed_weight_share[b]-(if(length(w$ids))sum(w$weights[outside])/sum(w$weights) else 0))<1e-14,
      "truncated-weight unseen-tail share")
  }
  prefix <- true_x_plan_prefix(bank,cfg,2L)
  for(n in c("predictive_scores","predictive_rng_states","reference_row_ids","draw_ids","draw_weights","screening_details","outside_observed_ids")) {
    check(identical(prefix[[n]],bank[[n]][1:2]),paste("nested prefix",n))
  }
  check(identical(prefix$outside_observed_weight_share,bank$outside_observed_weight_share[1:2]),"weight-share prefix")
  check(prefix$planning_ess==quantile(bank$draws$ess[1:2],cfg$xi,names=FALSE,type=cfg$quantile_type),"prefix planning quantile")
  check(prefix$n_cc_plan==max(ceiling(cfg$rho_min*cfg$M),ceiling(cfg$M-prefix$planning_ess)),"prefix initial CC arithmetic")
  check(fails(true_x_plan_prefix(bank,cfg,4L)),"prefix cannot expand raw bank")
  changed <- cfg;changed$rho_min<-.2
  check(fails(true_x_plan_prefix(bank,changed,2L)),"prefix refuses altered recruitment rule")
  changed <- cfg;changed$M<-138L
  check(fails(true_x_plan_bank(frozen,changed,xb)),"raw reference size cannot change silently")
  changed <- frozen;changed$radius<-changed$radius+.01
  check(fails(true_x_plan_bank(changed,cfg,xb)),"fixed support radius sealed")
  # Range restriction makes all empirical/BB future scores incapable of adding
  # a historical score outside [a,b], independently of the radius size.
  s <- true_x_screening_details(c(-1,0,1),c(-2,-1,0,1,2),100,paste0("H",1:5))
  check(identical(s$selected_ids,c("H2","H3","H4")),"observed-range support excludes unseen tail despite huge radius")
  empty <- true_x_screening_details(c(0,0),c(-1,1),0,c("H1","H2"))
  check(!any(empty$intersection_mask)&&length(empty$selected_ids)==0L,"empty screening pool")
  point <- true_x_screening_details(c(2,2),c(1,2,3),0,c("A","B","C"))
  check(identical(point$selected_ids,"B")&&point$lower==point$upper,"exact zero-radius point mass without jitter")
  check(fails(true_x_screening_details(c(0,NA_real_),1,0,"H")),"invalid numeric screening is explicit failure")
  check(fails(true_x_screening_details(c(0,1),0,0,c("H","H"))),"software identity error remains error")
  oracle <- plan$frozen_providers[["packet01__oracle_population_density_ratio"]]
  ob <- true_x_plan_bank(oracle,cfg,xb)
  check(identical(ob$xbank_signature,bank$xbank_signature)&&identical(ob$reference_row_ids,bank$reference_row_ids),"same physical X across providers")
  upper <- log(1/cfg$lambda)+log(cfg$n_S/cfg$n_H)
  check(all(unlist(ob$predictive_scores)<=upper),"true-X oracle bound")
  check(max(abs(ob$predictive_scores[[1]]-oracle_population_density_ratio(xb$cohorts[[1]],.5,68,230)$source_logit))<1e-14,
    "oracle fixed source offset")
  density <- oracle_population_density_ratio(xb$cohorts[[1]],.5,68,230)
  independently_mixed <- log(.5*exp(density$log_f_trial)+.5*exp(density$log_f_shift))
  check(max(abs(density$log_f_history-independently_mixed))<1e-12,
    "joint mixture density combines whole component products")
  check(max(abs(density$source_logit-density$log_ratio-log(68/230)))<1e-14,
    "unscreened source logit uses original source proportion")
  zero_mix <- oracle_population_density_ratio(xb$cohorts[[1]],0,68,230)
  check(all(is.finite(zero_mix$log_ratio))&&
    max(abs(zero_mix$log_ratio-(zero_mix$log_f_trial-zero_mix$log_f_shift)))<1e-12,
    "lambda zero is the complete trial versus shifted joint log ratio")
  tail_x <- xb$cohorts[[1]][1:2,,drop=FALSE]
  tail_x$X5 <- c(1000,-1000);tail_x$X6 <- c(-1000,1000)
  tail_density <- oracle_population_density_ratio(tail_x,.5,68,230)
  tail_zero <- oracle_population_density_ratio(tail_x,0,68,230)
  check(all(is.finite(tail_density$log_ratio))&&all(is.finite(tail_density$source_logit))&&
    all(tail_density$log_ratio<=log(2)),"log-domain joint mixture retains finite extreme-tail log scores")
  check(all(is.finite(tail_zero$log_ratio)),"lambda zero extreme-tail log ratio remains representable")
  tagged <- xb$cohorts[[1]];tagged$Y<-rep(0:1,length.out=nrow(tagged))
  tagged$hist_component<-"changed_label";tagged$treatment<-1L
  check(identical(pilot_source_scores(frozen$fit,tagged),pilot_source_scores(frozen$fit,xb$cohorts[[1]]))&&
    identical(pilot_source_scores(oracle$fit,tagged),pilot_source_scores(oracle$fit,xb$cohorts[[1]])),
    "working and oracle direct scores ignore outcomes treatment and component labels")
  enriched <- frozen$stage1;enriched$Y<-1L;enriched$hist_component<-"modified";enriched$treatment<-"modified"
  blind <- prediction_freeze_provider(enriched,frozen$historical,cfg,"working",fit=frozen$fit)
  check(identical(blind$z_trial,frozen$z_trial)&&identical(blind$radius,frozen$radius),"non-input fields do not influence provider")
  unavailable <- frozen;unavailable$status<-"unavailable";unavailable$reason<-"deterministic_unit_unavailable"
  unavailable$signature<-.simulation_signature(unclass(unavailable)[setdiff(names(unavailable),"signature")])
  ub <- true_x_plan_bank(unavailable,cfg,xb)
  check(ub$status=="numerical_fallback"&&is.na(ub$planning_ess)&&ub$ec_credit==0&&ub$n_cc_plan==cfg$M,
    "unavailable ESS distinct from zero recruitment credit")
  check(all(!ub$draws$available)&&all(is.na(ub$draws$ess)),"unavailable draws retained rather than discarded")
  ef <- prediction_freeze_provider(frozen$stage1,frozen$historical[0,,drop=FALSE],cfg,"working")
  eb <- true_x_plan_bank(ef,cfg,xb)
  check(eb$status=="empty_history"&&eb$planning_ess==0&&eb$ec_credit==0&&nrow(eb$draws)==0L,
    "genuine empty historical source has ESS zero")
  constant_cfg <- cfg;constant_cfg$lambda<-1
  constant_fit <- oracle$fit;constant_fit$lambda<-1
  constant <- prediction_freeze_provider(oracle$stage1,oracle$historical,constant_cfg,oracle$provider,fit=constant_fit)
  cb <- true_x_plan_bank(constant,constant_cfg,xb)
  check(cb$status=="available"&&constant$radius==0&&all(cb$draws$ess==230),"true-X point mass is valid separately from Normal model failure")
  check(cb$prediction_distribution_state=="point_mass_scores"&&all(vapply(cb$predictive_scores,function(z)length(unique(z))==1L,logical(1))),
    "point mass score identity retained")
  # Local original Normal regression: one old recorded cohort, same old stream;
  # this is deterministic replay and is not an additional MC bank.
  saved <- readRDS(file.path(root,"banks","packet01__working__normal__1.rds"))$value
  replay_cfg <- cfg;replay_cfg$B<-1L
  replay <- prediction_plan_bank(frozen$stage1,frozen$historical,replay_cfg,
    saved$predictive_rng_states[[1L]]$before,"working","normal",frozen)
  check(identical(replay$predictive_scores,saved$predictive_scores[1L])&&identical(replay$draw_ids,saved$draw_ids[1L]),
    "original Normal input/stream scores and membership unchanged")
  check(identical(replay$draw_weights,saved$draw_weights[1L]),"original Normal weights/truncation/ESS unchanged")
  check(identical(original_functions,lapply(c("plan_ec_information","prototype_source_scores","source_odds_weights",
    "prototype_support_indices",".prototype_draw_baselines"),get)),"production and old pilot bindings untouched")
  rng_after <- if(exists(".Random.seed",envir=.GlobalEnv,inherits=FALSE))get(".Random.seed",envir=.GlobalEnv) else NULL
  check(identical(rng_before,rng_after)&&identical(kind_before,RNGkind()),"tests preserve caller RNG state")
  cat("True-X model checks passed:",checks,"; deterministic fixtures/saved replay; new random bank count 0.\n")
  invisible(checks)
}
