# Sealed plan/budget and checkpoint/resume tests with local mock providers only.
# No actual baseline packet, Stage2 path or bootstrap bank is executed.
source("R/load_precision_pilot.R")
run_precision_controller_tests <- function() {
  checks <- 0L
  check <- function(ok,label) {checks <<- checks+1L;if(!isTRUE(ok))stop("Precision controller: ",label)}
  fails <- function(expr) inherits(tryCatch({force(expr);NULL},error=identity),"error")
  scratch <- tempfile("precision-controller-unit-"); dir.create(scratch)
  on.exit(unlink(scratch,recursive=TRUE),add=TRUE)
  source_file <- file.path(scratch,"immutable_unit_source.R"); writeLines("# unit source",source_file)
  plan <- prepare_precision_pilot(source_files=source_file)
  check(nrow(plan$tasks)==39L && nrow(plan$rng_schedule)==50L,"fixed task and physical state counts")
  check(identical(as.integer(table(factor(plan$tasks$phase,levels=c("packets","evaluation","source_banks","stage2","bootstrap")))),
    c(2L,1L,12L,12L,12L)),"phase budgets")
  check(!any(plan$rng_schedule$rng_state %in% .pilot8_prior_states(plan$prior_rng_sources$path)),"no registered state reuse")
  changed <- plan; changed$tasks$B[changed$tasks$phase=="stage2"][1L] <- 500L
  changed$plan_signature <- .simulation_signature(changed[setdiff(names(changed),"plan_signature")])
  check(fails(.validate_precision_pilot_plan(changed)),"re-signed out-of-budget task refused")
  changed <- plan; changed$evaluation_per_source <- 2000L
  changed$plan_signature <- .simulation_signature(changed[setdiff(names(changed),"plan_signature")])
  check(fails(.validate_precision_pilot_plan(changed)),"re-signed evaluation expansion refused")
  changed <- plan; changed$components[[1L]] <- parallel::nextRNGStream(changed$components[[1L]])
  changed$rng_schedule$rng_state[1L] <- paste(changed$components[[1L]],collapse=":")
  changed$plan_signature <- .simulation_signature(changed[setdiff(names(changed),"plan_signature")])
  check(fails(.validate_precision_pilot_plan(changed)),"re-signed foreign component state refused")
  check(!any(c("force","test_runner","selected_candidate_id") %in% names(formals(run_precision_pilot))),"no public override")
  tiny <- data.frame(id="unit",X1=0,X2=0,X3=0,X4=-5,X5=0,X6=0)
  calls <- new.env(parent=emptyenv()); calls$stage2 <- 0L;calls$source <- 0L;calls$bootstrap <- 0L
  calls$baseline <- 0L;calls$fail_second <- TRUE
  env <- new.env(parent=environment(run_precision_pilot))
  env$generate_prototype_data <- function(...) {
    calls$baseline <- calls$baseline+1L
    list(stage1=tiny,historical=tiny,trial_candidates=tiny,truth=list(unit_test=TRUE))
  }
  env$with_prototype_rng <- function(stream,expr) tiny # do not evaluate DGP expression
  env$pilot_source_plan_bank <- function(...) {calls$source<-calls$source+1L;list(unit_test_mock=TRUE)}
  env$pilot_source_plan_prefix <- function(...) list(n_cc_plan=140L,unit_test_mock=TRUE)
  env$.pilot8_stage2 <- function(data,planning,config,streams) {
    calls$stage2 <- calls$stage2+1L
    if(calls$fail_second && calls$stage2==2L) stop("injected local mock interruption")
    list(config=config,outcomes=list(trial=tiny),locked_outcomes=tiny,
      implementation=list(ec_eligible=FALSE),final_review=list(unit_test_mock=TRUE),unit_test_mock=TRUE)
  }
  env$pilot_analyze_bootstrap_prefixes <- function(...) {calls$bootstrap<-calls$bootstrap+1L;list(unit_test_mock=TRUE)}
  env$write_precision_pilot_summary <- function(result) invisible(result$records)
  runner <- run_precision_pilot;environment(runner)<-env
  path <- file.path(scratch,"interrupted")
  check(fails(runner(plan,path)),"engineering interruption stops")
  partial <- read_precision_pilot(path)
  check(partial$manifest$status=="failed" && sum(partial$records$status=="failed")==1L,"failed requested slot retained")
  complete_before <- partial$records[partial$records$status=="completed",,drop=FALSE]
  before_counts <- c(calls$baseline,calls$source)
  failures <- list.files(file.path(path,"failures"),full.names=TRUE)
  check(length(failures)==1L && !readRDS(failures[1L])$statistical_decision_assigned,"failure snapshot assigns no statistical decision")
  calls$fail_second <- FALSE
  done <- runner(plan,path,resume=TRUE)
  check(all(done$records$status=="completed") && nrow(done$records)==39L,"resume completes original requested slots")
  check(identical(before_counts,c(calls$baseline,calls$source)),"completed baseline/planning tasks not rerun")
  index <- match(complete_before$task_id,done$records$task_id)
  check(identical(complete_before$checkpoint_md5,done$records$checkpoint_md5[index]),"completed checkpoint bytes preserved")
  check(calls$stage2==13L && calls$bootstrap==12L,"only failed mock Stage2 task retried; fixed bank counts")
  check(sum(done$records$attempts==2L)==1L,"attempt ledger retains one retry")
  counts <- c(calls$baseline,calls$source,calls$stage2,calls$bootstrap)
  again <- runner(plan,path,resume=TRUE)
  check(identical(counts,c(calls$baseline,calls$source,calls$stage2,calls$bootstrap)),"completed resume calls no provider")
  check(identical(done$records,again$records),"completed records unchanged")
  foreign <- plan;foreign$master_seed<-20261101L
  check(fails(runner(foreign,path,resume=TRUE)),"different plan refused")
  p2 <- file.path(scratch,"progress_interrupted")
  check(fails(runner(plan,p2,progress=function(...)stop("injected progress failure"))),"progress error stops")
  pp <- read_precision_pilot(p2)
  check(sum(pp$records$status=="completed")==1L && !any(pp$records$status=="failed"),"progress error preserves completed task")
  progress_failure <- readRDS(list.files(file.path(p2,"failures"),full.names=TRUE)[1L])
  check(progress_failure$completed_checkpoint_preserved && progress_failure$stage=="progress_callback","progress failure saved separately")
  repaired <- runner(plan,p2,resume=TRUE)
  check(all(repaired$records$status=="completed") && repaired$records$attempts[1L]==1L,"progress recovery adopts completed task")
  cat("Precision-controller checks passed:",checks,"; actual Stage2/bootstrap calls: 0.\n")
  invisible(checks)
}
if(sys.nframe()==0L)run_precision_controller_tests()
