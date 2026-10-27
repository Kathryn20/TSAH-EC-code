# Deterministic mocks and one saved Normal cohort replay only. No additional
# independent pilot X, planning banks, bootstrap resamples or trial is generated.
run_precision11_adapter_tests <- function(root="results/batch8_pilot/20261027_batch8") {
  checks <- 0L
  check <- function(x,label) {checks<<-checks+1L;if(!isTRUE(x))stop("Batch11 adapter: ",label)}
  fails <- function(expr)inherits(tryCatch({force(expr);NULL},error=identity),"error")
  near <- function(x,y)isTRUE(all.equal(x,y,tolerance=1e-12))
  names_protected <- c("prediction_plan_bank",".pilot_bootstrap_budget",
    ".validate_pilot_bootstrap_bank","pilot_bootstrap_bank","pilot_bootstrap_bank_prefix",
    "pilot_analyze_bootstrap_prefixes","plan_ec_information","bootstrap_prototype_ate","analyze_stage2")
  before <- lapply(names_protected,get)
  old_rng <- if(exists(".Random.seed",envir=.GlobalEnv,inherits=FALSE))get(".Random.seed",envir=.GlobalEnv)else NULL
  old_kind <- RNGkind()
  plan <- readRDS("results/batch9_pilot/20261027_batch9/plan.rds")
  frozen <- plan$frozen_providers[["packet01__working"]]
  cfg <- plan$config;cfg$B <- 1L
  saved <- readRDS("results/batch9_pilot/20261027_batch9/banks/packet01__working__normal__1.rds")$value
  got <- precision11_plan_bank(frozen$stage1,frozen$historical,cfg,
    saved$predictive_rng_states[[1L]]$before,fit=frozen$fit)
  check(identical(got$predictive_scores,saved$predictive_scores[1L]),"same old Normal stream scores")
  check(identical(got$draw_ids,saved$draw_ids[1L]),"same old Normal EC membership")
  check(identical(got$draw_weights,saved$draw_weights[1L]),"same old weights truncation and ESS")
  check(identical(got$predictive_rng_states,saved$predictive_rng_states[1L]),"same old Normal RNG before and after")
  check(got$prediction_method=="normal"&&got$pilot_method=="working"&&
    got$precision11_adapter$cap==2000L,"only working Normal isolated adapter")
  runner <- .precision11_prediction_runner();parts <- as.list(body(runner));i<-attr(runner,"precision11_guard_index")
  changed_guard <- parts[[i]]
  parts[[i]] <- as.list(body(prediction_plan_bank))[[i]]
  check(identical(as.call(parts),body(prediction_plan_bank)),"all non-budget prediction expressions identical")
  env <- new.env(parent=baseenv());env$config <- list(B=2000L)
  check(!fails(eval(changed_guard,env)),"isolated guard accepts 2000 without simulation")
  env$config$B <- 2001L
  check(fails(eval(changed_guard,env)),"isolated guard refuses expanded budget")
  high <- cfg;high$B <- 2001L
  check(fails(precision11_plan_bank(frozen$stage1,frozen$historical,high,
    saved$predictive_rng_states[[1L]]$before,fit=frozen$fit)),"public adapter refuses B2001")
  high$B <- 2000L
  check(fails(prediction_plan_bank(frozen$stage1,frozen$historical,high,
    saved$predictive_rng_states[[1L]]$before,"working","normal",frozen)),"old B250 cap unchanged")
  check(fails(precision11_plan_bank(frozen$stage1,frozen$historical,cfg,
    saved$predictive_rng_states[[1L]]$before,fit=plan$frozen_providers[["packet01__oracle_population_density_ratio"]]$fit)),
    "oracle cannot enter working-only adapter")

  bootenv <- .precision11_bootstrap_environment()
  for(name in c(".validate_pilot_bootstrap_bank","pilot_bootstrap_bank",
    "pilot_bootstrap_bank_prefix","pilot_analyze_bootstrap_prefixes")) {
    check(identical(body(get(name,envir=bootenv)),body(get(name))),paste("unchanged bootstrap body",name))
    check(identical(environment(get(name,envir=bootenv)),bootenv),paste("private dependency binding",name))
  }
  check(identical(.precision11_bootstrap_budget(c(2,250,1000,2000)),c(2L,250L,1000L,2000L)),"isolated bootstrap budget range")
  for(x in list(1L,2001L,NA_real_,Inf,2.5,"1000",complex(real=1000)))
    check(fails(.precision11_bootstrap_budget(x)),"invalid bootstrap budget refused")
  check(fails(.pilot_bootstrap_budget(1000L)),"old Bboot500 cap unchanged")

  unitbank <- function(branch="hybrid",maximum=2000L,failure_at=NULL,
      sizes=c(E=2L,CC=2L,EC=3L),stream=saved$predictive_rng_states[[1L]]$before) {
    n <- if(is.null(failure_at))maximum else failure_at
    values <- .1+.01*sin(seq_len(n));valid <- rep(TRUE,n);reason <- rep("",n)
    if(!is.null(failure_at)){valid[n]<-FALSE;values[n]<-NA_real_;reason[n]<-"deterministic_unit_failure"}
    if(branch=="cc_only")sizes["EC"]<-0L
    index <- list(E=rep(1L,sizes[["E"]]),CC=rep(1L,sizes[["CC"]]),EC=rep(1L,sizes[["EC"]]))
    draws <- data.frame(branch=rep(branch,n),draw=seq_len(n),estimate=values,valid=valid,reason=reason)
    result <- list(draws=draws,indices=rep(list(index),n),se=if(all(valid))sd(values)else NA_real_,
      successful=all(valid),failure_reason=if(all(valid))NULL else reason[n])
    out <- list(schema="tsah_bootstrap_precision_bank_v1",branch=branch,max_budget=maximum,
      input_signature="deterministic_unit_fixture_not_MC",strata_sizes=sizes,stream=stream,
      draws=draws,indices=result$indices,slots=.pilot_bootstrap_bank_slots(draws,maximum,branch),
      maximum_bank_result=result,test_only=TRUE)
    out$bank_signature <- .pilot_bootstrap_hash(out);out
  }
  fixture <- unitbank()
  check(fails(.validate_pilot_bootstrap_bank(fixture)),"old bank validator still refuses 2000")
  for(k in c(250L,500L,1000L,2000L)) {
    p <- precision11_bootstrap_bank_prefix(fixture,k)
    check(p$successful&&near(p$se,sd(fixture$draws$estimate[seq_len(k)])),paste("prefix independent sd",k))
    check(identical(p$indices,fixture$indices[seq_len(k)]),paste("nested repeated indices",k))
  }
  check(anyDuplicated(precision11_bootstrap_bank_prefix(fixture,1000L)$indices[[1L]]$EC)>0L,"bootstrap duplicate observations retained")
  failed <- unitbank(failure_at=1001L)
  check(precision11_bootstrap_bank_prefix(failed,1000L)$successful,"late failure leaves shorter prefix valid")
  p <- precision11_bootstrap_bank_prefix(failed,2000L)
  check(!p$successful&&nrow(p$draws)==1001L&&!p$draws$valid[1001L]&&is.na(p$se),"failed draw not deleted or replaced")
  check(sum(!failed$slots$attempted)==999L,"unattempted slots distinct from statistical failures")
  bad <- fixture;bad$draws$estimate[1L]<-0
  check(fails(precision11_bootstrap_bank_prefix(bad,1000L)),"changed bank bytes rejected")

  # Exercise actual whole-analysis dispatch using fixed prior data and fake
  # deterministic banks. This performs point fits only, not any resample draw.
  packet <- readRDS(file.path(root,"stage2","packet01__H1__B100.rds"))$value
  trial <- packet$outcomes$trial;ec <- packet$locked_outcomes
  calls <- character()
  bootenv$pilot_bootstrap_bank <- function(trial,locked_ec,config,stream,branch,audit=NULL) {
    calls <<- c(calls,branch)
    unitbank(branch,config$B_boot,if(branch=="hybrid")1001L else NULL,
      sizes=c(E=sum(trial$arm=="E"),CC=sum(trial$arm=="CC"),EC=nrow(locked_ec)),stream=stream)
  }
  wrapper <- precision11_bootstrap_prefixes
  wrapper_env <- new.env(parent=environment(wrapper));wrapper_env$.precision11_bootstrap_environment <- function()bootenv
  environment(wrapper)<-wrapper_env
  out <- wrapper(trial,ec,packet$config,packet$streams,final_review=packet$final_review,
    ec_eligible=packet$implementation$ec_eligible)
  check(identical(calls,c("hybrid","cc_only")),"one lazy bank per analysis branch")
  check(identical(out$summary$analysis_branch,c("hybrid","hybrid","hybrid","cc_only")),"whole-analysis fallback starts at affected larger budget")
  ccpoint <- mean(trial$Y[trial$arm=="E"])-mean(trial$Y[trial$arm=="CC"])
  check(out$summary$estimate[4L]==ccpoint,"fallback recomputes CC-only point estimate")
  check(length(unique(out$summary$estimate[1:3]))==1L,"point invariant within fixed hybrid branch")
  check(near(out$analyses$`2000`$se,sd(out$branch_banks$cc_only$draws$estimate)),"whole CC SE uses complete CC bank")
  check(all(vapply(out$analyses,function(x)identical(x$locked_ids,ec$id),logical(1))),"fallback preserves locked IDs")
  check(out$summary$attempted_hybrid[4L]==1001L&&out$summary$attempted_cc[4L]==2000L,"all attempted and failed branch draws retained")
  check(identical(out$integrity_signature,.pilot_bootstrap_hash(out[setdiff(names(out),"integrity_signature")])),"adapter output seal includes separate provenance")
  check(out$test_only&&!out$calibration_run&&!out$independent_validation_run,"isolated pilot qualification unchanged")
  bootenv$pilot_bootstrap_bank <- function(...)stop("deterministic unit software error")
  err <- tryCatch(wrapper(trial,ec,packet$config,packet$streams,budgets=250L,final_review=packet$final_review),error=identity)
  check(inherits(err,"tsah_bootstrap_precision_error")&&!err$partial_output$statistical_decision_assigned_for_error,
    "software error keeps partial context and no statistical decision")
  check(identical(before,lapply(names_protected,get)),"all legacy and production bindings unchanged")
  after_rng <- if(exists(".Random.seed",envir=.GlobalEnv,inherits=FALSE))get(".Random.seed",envir=.GlobalEnv)else NULL
  check(identical(old_rng,after_rng)&&identical(old_kind,RNGkind()),"caller RNG preserved")
  cat("Batch11 adapter checks:",checks,"; new Monte Carlo banks/trials: 0.\n")
  invisible(checks)
}
