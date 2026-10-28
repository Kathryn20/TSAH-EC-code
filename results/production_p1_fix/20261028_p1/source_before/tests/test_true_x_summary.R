# Deterministic analytic identities only: no new random bank or patient generation.
run_true_x_summary_tests <- function() {
  checks <- 0L
  check <- function(x,label) {checks<<-checks+1L;if(!isTRUE(x))stop("true-X summary: ",label)}
  fit <- structure(list(covariates=paste0("X",1:6),center=stats::setNames(c(.4,.3,.2,-4,2,3),paste0("X",1:6)),
    scale=stats::setNames(c(2,3,4,5,6,7),paste0("X",1:6)),
    model=list(coefficients=c(-2,.2,.6,-.8,1,1.2,-1.4))),class="prototype_source_fit")
  parts <- working_trial_score_components(fit)
  check(nrow(parts)==8L&&abs(sum(parts$probability)-1)<1e-15,"eight joint binary components sum to one")
  slope <- fit$model$coefficients[-1L]/fit$scale
  direct_intercept <- fit$model$coefficients[1L]-sum(slope*fit$center)
  check(isTRUE(all.equal(parts$mean,direct_intercept+drop(as.matrix(parts[paste0("X",1:3)])%*%slope[1:3])-5*slope[4L],check.attributes=FALSE)),
    "original centering and scale in mixture means")
  check(all(abs(parts$sd-sqrt(sum((slope[4:6]*c(.1,.25,.25))^2)))<1e-15),"trial independent Gaussian variances")
  for(q in c(-Inf,-10,-2,-.5,0,1,10,Inf)) {
    expected <- sum(parts$probability*stats::pnorm(q,parts$mean,parts$sd))
    check(abs(working_trial_score_cdf(q,fit)-expected)<1e-14,paste("CDF independent weighted Normal arithmetic",q))
  }
  constant <- fit;constant$model$coefficients <- c(3,rep(0,6))
  check(all(working_trial_score_components(constant)$point_mass),"constant fit point masses no jitter")
  check(identical(working_trial_score_cdf(c(2,3,4),constant),c(0,1,1)),"nonstrict point-mass CDF")
  check(identical(working_trial_score_cdf(c(2,3,4),constant,TRUE),c(0,0,1)),"strict point-mass CDF")
  discrete <- constant;discrete$model$coefficients[2L] <- 2
  p <- working_trial_score_components(discrete)
  for(q in unique(p$mean)) {
    check(abs(working_trial_score_cdf(q,discrete)-sum(p$probability[p$mean<=q]))<1e-15,"binary atoms nonstrict")
    check(abs(working_trial_score_cdf(q,discrete,TRUE)-sum(p$probability[p$mean<q]))<1e-15,"binary atoms strict")
  }
  sample <- c(-1,-1,0,2,2,3)
  qs <- c(-Inf,-2,-1,-.5,0,2,3,4,Inf)
  check(identical(.true_x_ecdf(qs,sample),vapply(qs,function(q)mean(sample<=q),numeric(1))),"MC nonstrict CDF at ties")
  check(identical(.true_x_ecdf(qs,sample,TRUE),vapply(qs,function(q)mean(sample<q),numeric(1))),"MC strict CDF at ties")
  for(L in c(-1,0,2))for(U in c(2,3))if(L<=U) {
    mass <- .true_x_ecdf(U,sample)-.true_x_ecdf(L,sample,TRUE)
    check(abs(mass-mean(sample>=L&sample<=U))<1e-15,"closed range mass retains boundary atoms")
  }
  bad <- fit;bad$scale[1L]<-0
  check(inherits(tryCatch(working_trial_score_components(bad),error=identity),"error"),"invalid scale stops")
  check(inherits(tryCatch(working_trial_score_cdf(NA_real_,fit),error=identity),"error"),"missing cutoff stops")
  # Conditional iid formula is a pure identity for true-X only; no shared-BB/Normal use.
  for(p in c(0,.001,.1,1)) {
    actual <- if(p>=1)1 else -expm1(140*log1p(-p))
    check(abs(actual-(1-(1-p)^140))<1e-13,"stable iid cohort-outside identity")
  }
  cat("true-X summary deterministic checks passed:",checks,"; new random cohorts: 0\n")
  invisible(checks)
}
if(sys.nframe()==0L)run_true_x_summary_tests()
