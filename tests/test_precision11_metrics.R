# Deterministic mathematical fixtures only. No RNG/bank/trial generation.
run_precision11_metric_tests <- function() {
  checks<-0L
  check<-function(x,label){checks<<-checks+1L;if(!isTRUE(x))stop("Precision11 metrics: ",label)}
  fails<-function(expr)inherits(tryCatch({force(expr);NULL},error=identity),"error")
  for(n in c(1L,2L,10L,250L,500L,1000L,2000L)) {
    ess<-seq_len(n)/20
    x<-precision11_planning_interval(ess,200,.1)
    l<-as.integer(stats::qbinom(.025,n,.5));u<-as.integer(stats::qbinom(.975,n,.5)+1)
    check(x$lower_rank==l&&x$upper_rank==u,paste("exact binomial ranks",n))
    check(x$continuous_reference_coverage>=.95,paste("rank coverage at least requested",n))
    lo<-if(l==0)0 else ess[l];hi<-if(u>n)Inf else ess[u]
    check(identical(c(x$ess_lower,x$ess_upper),c(lo,hi)),paste("order statistics/support",n))
    expected<-c(max(20,ceiling(200-hi)),max(20,ceiling(200-lo)))
    check(identical(c(x$cc_lower,x$cc_upper),expected),paste("monotone CC interval",n))
  }
  x<-precision11_planning_interval(rep(0,1000),140,.1)
  check(x$status=="available"&&x$ess_lower==0&&x$ess_upper==0&&x$cc_width==0&&x$cc_lower==140,"empty contributions retain zero")
  x<-precision11_planning_interval(rep(50,1000),140,.1)
  check(x$cc_width==0&&x$cc_width_pass&&x$cc_lower==90,"ties yield conservative point interval")
  x<-precision11_planning_interval(c(0,NA_real_,3),140,.1)
  check(x$status=="unavailable"&&x$n_requested==3&&x$n_unavailable==1&&is.na(x$cc_width_pass),"unavailable slots not discarded")
  x<-precision11_planning_interval(1,140,.1)
  check(is.infinite(x$raw_ess_lower)&&x$raw_ess_lower<0&&is.infinite(x$raw_ess_upper)&&x$cc_upper==140&&x$cc_lower==14,"unbounded rank endpoints safely map known support")
  x<-precision11_planning_interval(rep(c(50,51),500),140,.1)
  check(x$cc_width==1&&x$cc_width_pass,"adjacent CC target tolerance")
  check(fails(precision11_planning_interval(c(-1,2),140,.1)),"negative ESS is data error")
  check(fails(precision11_planning_interval(c(1,Inf),140,.1)),"infinite ESS is data error")
  check(fails(precision11_planning_interval(1:10,140,0)),"invalid rho rejected")
  check(fails(precision11_planning_interval(1:10,140,.1,xi=1)),"invalid quantile rejected")
  for(x in list(c(-2,-1,0,1,2),rep(c(-1,1),500),c(rep(0,999),10),seq(-1,1,length.out=2000))) {
    r<-precision11_se_mcse(x);k<-length(x);s2<-sum((x-mean(x))^2)/(k-1)
    m4<-sum((x-mean(x))^4)/k
    v<-(m4-((k-3)/(k-1))*s2^2)/k
    check(isTRUE(all.equal(r$se,sqrt(s2),tolerance=1e-14)),"SD independent arithmetic")
    check(isTRUE(all.equal(r$relative_mcse,sqrt(v)/(2*s2),tolerance=1e-14)),"fourth-moment relative MCSE arithmetic")
    check(isTRUE(all.equal(r$normal_relative_reference,1/sqrt(2*(k-1)),tolerance=0)),"Normal reference is labelled approximation")
    check(identical(r$relative_mcse_pass,r$relative_mcse<=.03),"authorized 3percent engineering target")
  }
  check(precision11_se_mcse(c(1,NA_real_,3))$status=="unavailable","unknown bootstrap estimate retained")
  check(precision11_se_mcse(rep(1,1000))$status=="unavailable","zero bootstrap variance is not perfect precision")
  check(precision11_se_mcse(numeric())$status=="unavailable","no bootstrap estimates unavailable")
  check(fails(precision11_se_mcse(c(1,Inf))),"infinite bootstrap estimate software/data error")
  check(.precision11_classify(c(TRUE,TRUE))=="supports1000","all known targets met")
  check(.precision11_classify(c(TRUE,FALSE))=="precision_issue","known precision failure retained")
  check(.precision11_classify(c(TRUE,NA))=="insufficient_evidence","unknown is not passing")
  check(.precision11_classify(c(FALSE,NA))=="precision_issue","known issue not hidden by unknown")
  check(.precision11_classify(logical())=="insufficient_evidence","empty is not certification")
  cat("Precision11 metric deterministic checks:",checks,"; new banks/trials:0.\n")
  invisible(checks)
}
if(sys.nframe()==0L) {
  source("development/pilots/pilot_precision11_metrics.R")
  run_precision11_metric_tests()
}
