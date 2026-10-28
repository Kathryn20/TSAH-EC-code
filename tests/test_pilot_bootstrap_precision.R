# Conditional/bootstrap adapter unit tests only: no recruited Stage 2 trial,
# complete two-stage trial, calibration or independent validation is generated.
source("R/load_simulation_pilots.R", local = FALSE)
source("development/pilots/pilot_bootstrap_precision.R", local = FALSE)

.unit_precision_bank <- function(branch = "hybrid", max_budget = 6L,
                                  failure_at = NULL, zero_prefix = FALSE) {
  n <- if (is.null(failure_at)) max_budget else failure_at
  values <- c(.1,.2,.3,.15,.25,.35)[seq_len(n)]
  if (zero_prefix) values[1:2] <- .1
  valid <- rep(TRUE, n)
  reasons <- rep("", n)
  if (!is.null(failure_at)) {
    valid[n] <- FALSE; values[n] <- NA_real_; reasons[n] <- "unit_prespecified_numerical_failure"
  }
  draws <- data.frame(branch = rep(branch,n), draw = seq_len(n), estimate = values,
    valid = valid, reason = reasons, stringsAsFactors = FALSE)
  sizes <- c(E=24L,CC=18L,EC=if(branch=="hybrid")60L else 0L)
  index <- list(E=rep(1:12,each=2L),CC=rep(1:9,each=2L),
    EC=if(branch=="hybrid")rep(1:30,each=2L) else integer())
  indices <- rep(list(index),n)
  result <- list(draws=draws,indices=indices,se=if(all(valid))sd(values) else NA_real_,
    successful=all(valid),failure_reason=if(all(valid))NULL else reasons[n])
  out <- list(schema="tsah_bootstrap_precision_bank_v1",branch=branch,max_budget=max_budget,
    input_signature="unit_constructed_bank_not_simulated",strata_sizes=sizes,
    stream=make_prototype_streams(9182L)[[if(branch=="hybrid")"bootstrap_hybrid" else "bootstrap_cc"]],
    draws=draws,indices=indices,slots=.pilot_bootstrap_bank_slots(draws,max_budget,branch),
    maximum_bank_result=result,test_only=TRUE)
  out$bank_signature <- .pilot_bootstrap_hash(out)
  out
}

run_pilot_bootstrap_precision_tests <- function() {
  checks <- 0L
  check <- function(value,label) {
    checks <<- checks+1L
    if(!isTRUE(value))stop("Bootstrap-precision check failed: ",label,call.=FALSE)
  }
  fails <- function(expr)inherits(tryCatch({force(expr);NULL},error=identity),"error")
  near <- function(x,y)isTRUE(all.equal(x,y,tolerance=1e-12))
  bank <- .unit_precision_bank()
  prefix <- pilot_bootstrap_bank_prefix(bank,2L)
  check(prefix$successful && near(prefix$se,sd(c(.1,.2))),"prefix SE independently recomputed")
  check(identical(prefix$indices,bank$indices[1:2]),"exact nested bootstrap index prefix")
  check(anyDuplicated(prefix$indices[[1L]]$EC)>0L && length(prefix$indices[[1L]]$EC)==60L,
    "repeated EC observations retain original multiplicity")
  check(nrow(bank$slots)==6L && all(bank$slots$attempted),"all maximum requested slots recorded")
  failed <- .unit_precision_bank(failure_at=4L)
  shorter <- pilot_bootstrap_bank_prefix(failed,2L)
  longer <- pilot_bootstrap_bank_prefix(failed,6L)
  check(shorter$successful && nrow(shorter$draws)==2L,"later failure cannot invalidate shorter prefix")
  check(!longer$successful && nrow(longer$draws)==4L && !longer$draws$valid[4L],
    "failed draw retained, no deletion or replacement")
  check(sum(!failed$slots$attempted)==2L && all(is.na(failed$slots$valid[5:6])),
    "unattempted slots remain distinct from invalid or valid draws")
  check(!pilot_bootstrap_bank_prefix(.unit_precision_bank(zero_prefix=TRUE),2L)$successful,
    "nonpositive prefix SE fails even if maximum bank SE is positive")
  check(fails(pilot_bootstrap_bank_prefix(bank,7L)),"prefix beyond fixed bank rejected")
  check(fails(pilot_bootstrap_bank_prefix(bank,1L)),"insufficient bootstrap prefix rejected")
  changed <- bank;changed$draws$estimate[1L]<-0
  check(fails(pilot_bootstrap_bank_prefix(changed,2L)),"bank tampering rejected")
  changed <- bank;changed$indices[[1L]]$EC<-1:30
  changed$maximum_bank_result$indices<-changed$indices
  changed$bank_signature<-.pilot_bootstrap_hash(changed[setdiff(names(changed),"bank_signature")])
  check(fails(pilot_bootstrap_bank_prefix(changed,2L)),"resigned index deduplication rejected")

  # Small fixed synthetic analysis fixture reused from the original analyzer's
  # unit-test construction. Baselines and deterministic outcomes are not a trial.
  config <- prototype_config(M=24L,n_H=120L,B=5L,B_boot=6L,seed=404L)
  streams <- make_prototype_streams(config$seed)
  data <- generate_prototype_data(config,streams)
  trial <- data$trial_candidates[seq_len(42L),,drop=FALSE]
  trial$arm <- c(rep("E",24L),rep("CC",18L))
  trial$Y <- c(rep(c(1,1,0,1,0,1),4L),rep(c(0,1,0),6L))
  external <- data$historical[seq_len(60L),,drop=FALSE]
  external$Y <- rep(c(0,1,0,1,1),12L)
  review <- list(eligible=TRUE,reason="unit_synthetic_harmonization_assumption",
    provenance="constructed_analysis_fixture_not_clinical_review",reviewed_ids=external$id,
    review_stage="final",outcome_blind=TRUE)
  inputs <- list(trial=trial,external=external,config=config,review=review)
  original_analyzer <- analyze_stage2
  original_bootstrap <- bootstrap_prototype_ate
  set.seed(832113L);before_rng<-.Random.seed;before_kind<-RNGkind()
  result <- pilot_analyze_bootstrap_prefixes(trial,external,config,streams,
    budgets=c(2L,4L,6L),final_review=review)
  check(identical(before_rng,.Random.seed)&&identical(before_kind,RNGkind()),"pilot preserves caller RNG")
  check(identical(analyze_stage2,original_analyzer)&&identical(bootstrap_prototype_ate,original_bootstrap),
    "legacy global analysis and bootstrap bindings unchanged")
  check(identical(inputs,list(trial=trial,external=external,config=config,review=review)),
    "completed data, targets and review remain byte-identical")
  check(all(result$summary$analysis_branch=="hybrid")&&all(result$summary$ci_available),
    "working hybrid analysis survives local bank adapter")
  check(length(unique(result$summary$estimate))==1L,"same branch point estimate invariant across budgets")
  check(length(result$branch_banks)==1L&&"hybrid"%in%names(result$branch_banks),
    "unused CC bank is never generated")
  check(all(vapply(result$analyses,function(z)identical(z$locked_ids,external$id),logical(1))),
    "all analyses retain exactly immutable locked EC membership")
  for(B in c(2L,4L,6L)) {
    one_config<-config;one_config$B_boot<-B
    direct<-analyze_stage2(trial,external,one_config,streams,final_review=review)
    one<-result$analyses[[as.character(B)]]
    plain<-setdiff(names(one),c("fit","hybrid_attempt"))
    # stats::binomial creates fresh closure environments at every fit; compare
    # exact scientific outputs and fitted numerical values, not their addresses.
    check(identical(one[plain],direct[plain])&&
      identical(one$fit$model$coefficients,direct$fit$model$coefficients)&&
      identical(one$fit$model$fitted.values,direct$fit$model$fitted.values)&&
      identical(one$hybrid_attempt[setdiff(names(one$hybrid_attempt),"fit")],
        direct$hybrid_attempt[setdiff(names(direct$hybrid_attempt),"fit")]),
      paste("unchanged analyzer exact same-stream science comparison",B))
    check(near(one$se,sd(one$bootstrap$estimate)),paste("SE independent sd",B))
    check(near(one$ci_lower,one$estimate-qnorm(.95)*one$se)&&
      near(one$ci_upper,one$estimate+qnorm(.95)*one$se),paste("normal CI recomputation",B))
  }
  boot_fits <- Filter(function(z)grepl("^bootstrap_hybrid_",z$stage)&&
    z$event=="source_fit_attempt"&&isTRUE(z$details$accepted),result$bank_audits$hybrid)
  check(length(boot_fits)==6L,"each maximum-bank resample refits the working Source PS")
  check(any(vapply(result$branch_banks$hybrid$indices,function(z)anyDuplicated(z$EC)>0L,logical(1))),
    "real working bootstrap preserves repeated EC indices")
  check(result$test_only&&!result$calibration_run&&!result$independent_validation_run,
    "precision output cannot claim calibration or validation")
  check(fails(pilot_analyze_bootstrap_prefixes(trial,external,config,streams,
    budgets=c(2L,2L),final_review=review)),"duplicate budget grid rejected")
  check(fails(pilot_analyze_bootstrap_prefixes(trial,external,config,streams,
    budgets=c(4L,2L),final_review=review)),"unsorted budget grid rejected")
  check(fails(pilot_analyze_bootstrap_prefixes(trial,external,config,streams,
    budgets=1000L,final_review=review)),"formal-size bank outside authorized pilot rejected")
  check(fails(pilot_analyze_bootstrap_prefixes(trial,external,config,streams,
    budgets=2L)),"eligible EC use requires explicit frozen final review")
  same_streams<-streams;same_streams$bootstrap_cc<-same_streams$bootstrap_hybrid
  check(fails(pilot_analyze_bootstrap_prefixes(trial,external,config,same_streams,
    budgets=2L,final_review=review)),"hybrid and CC components cannot share stream")

  # Local unit environment substitutes only bank observations, not the public
  # analyzer or any global binding. These are predetermined fake draw banks.
  fake_env <- new.env(parent=environment(pilot_analyze_bootstrap_prefixes))
  bank_calls<-character()
  fake_env$pilot_bootstrap_bank<-function(trial,locked_ec,config,stream,branch,audit=NULL) {
    bank_calls<<-c(bank_calls,branch)
    .unit_precision_bank(branch,6L,if(branch=="hybrid")4L else NULL)
  }
  unit_pilot<-pilot_analyze_bootstrap_prefixes;environment(unit_pilot)<-fake_env
  fallback<-unit_pilot(trial,external,config,streams,budgets=c(2L,4L,6L),final_review=review)
  check(identical(bank_calls,c("hybrid","cc_only")),"at most one lazy bank per branch; no failed draw replaced")
  check(identical(fallback$summary$analysis_branch,c("hybrid","cc_only","cc_only")),
    "failure changes whole analysis only for affected larger budgets")
  cc_point<-mean(trial$Y[trial$arm=="E"])-mean(trial$Y[trial$arm=="CC"])
  check(all(fallback$summary$estimate[2:3]==cc_point),"whole-analysis fallback recomputes CC-only point")
  check(near(fallback$analyses$`4`$se,sd(c(.1,.2,.3,.15)))&&
    near(fallback$analyses$`6`$se,sd(c(.1,.2,.3,.15,.25,.35))),
    "fallback SE uses complete CC prefix rather than mixed hybrid draws")
  check(all(vapply(fallback$analyses,function(z)identical(z$locked_ids,external$id),logical(1))),
    "fallback does not reopen EC lock or recruitment")
  fake_env$pilot_bootstrap_bank<-function(trial,locked_ec,config,stream,branch,audit=NULL)
    .unit_precision_bank(branch,6L,if(branch=="hybrid")4L else 5L)
  terminal<-unit_pilot(trial,external,config,streams,budgets=c(2L,4L,6L),final_review=review)
  check(terminal$analyses$`6`$analysis_status=="no_valid_inference"&&
    terminal$analyses$`6`$phi2==0L&&!terminal$analyses$`6`$ci_available,
    "CC failure retains known terminal decision with no CI")
  fake_env$pilot_bootstrap_bank<-function(...)stop("unit programming error")
  error<-tryCatch(unit_pilot(trial,external,config,streams,budgets=2L,final_review=review),error=identity)
  check(inherits(error,"tsah_bootstrap_precision_error")&&
    identical(conditionMessage(error$parent),"unit programming error"),
    "software error propagates instead of becoming statistical nonrejection")
  check(!error$partial_output$statistical_decision_assigned_for_error&&
    length(error$partial_output$analyses)==0L,"software error carries saveable partial context without decision")
  check(identical(analyze_stage2,original_analyzer)&&identical(bootstrap_prototype_ate,original_bootstrap),
    "unit-local injection leaves original kernels unchanged")
  cat("Bootstrap-precision pilot checks passed:",checks,
    "; constructed fixed data and tiny conditional bootstraps only; complete trials: 0.\n")
  invisible(checks)
}

if(sys.nframe()==0L)run_pilot_bootstrap_precision_tests()
