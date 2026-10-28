# Mocked control-flow tests only: no new X, outcomes or planning draws generated.
source("R/load_true_x_pilot.R")

run_true_x_controller_tests <- function() {
  checks <- 0L
  check <- function(x,label) { checks <<- checks+1L; if(!isTRUE(x)) stop("true-X controller: ",label) }
  fails <- function(expr) inherits(tryCatch({force(expr);NULL},error=identity),"error")
  resign <- function(x) {x$plan_signature <- .simulation_signature(x[setdiff(names(x),"plan_signature")]);x}
  scratch <- tempfile("true-x-controller-unit-");dir.create(scratch)
  on.exit(unlink(scratch,recursive=TRUE),add=TRUE)
  src <- file.path(scratch,"unit_source.R");writeLines("# deterministic mocked tests",src)
  plan <- prepare_true_x_pilot(source_files=src)
  check(nrow(plan$tasks)==18L && sum(plan$tasks$kind=="x_bank")==6L &&
        sum(plan$tasks$kind=="score_bank")==12L,"fixed physical/view task counts")
  check(nrow(plan$rng_schedule)==6L && length(plan$streams)==6L,"only physical banks allocate RNG")
  check(plan$prior_rng_state_count==length(.prediction9_prior_states(plan$prior_rng_sources$path)) &&
        !any(plan$rng_schedule$rng_state %in% .prediction9_prior_states(plan$prior_rng_sources$path)),"full prior registry and disjoint streams")
  check(identical(plan$B_grid,c(50L,100L,250L)) && plan$new_baseline_rows==210000L &&
        plan$new_physical_reference_cohorts==1500L,"fixed budget")
  check(plan$Stage2_executions==0L && plan$actual_enrollment==0L && plan$new_outcomes==0L &&
        plan$final_bootstrap_executions==0L && is.null(plan$winner),"no trial/inference/winner")
  for(field in c("M","B","xi","rho_min")) {
    bad <- plan;bad$config[[field]] <- bad$config[[field]]+1
    check(fails(.validate_true_x_plan(resign(bad))),paste("re-signed config change rejected",field))
  }
  bad <- plan;bad$tasks$B_max[1L] <- 500L
  check(fails(.validate_true_x_plan(resign(bad))),"expanded task budget refused")
  bad <- plan;bad$streams[[1L]] <- parallel::nextRNGStream(bad$streams[[1L]])
  check(fails(.validate_true_x_plan(resign(bad))),"changed RNG stream refused")
  bad <- plan;bad$winner <- "manually_asserted"
  check(fails(.validate_true_x_plan(resign(bad))),"asserted winner refused")
  bad <- plan;bad$packets$packet01$stage1$X1[1L] <- 1-bad$packets$packet01$stage1$X1[1L]
  check(fails(.validate_true_x_plan(resign(bad))),"modified inherited data refused")
  calls <- new.env(parent=emptyenv());calls$n <- 0L;calls$fail <- TRUE
  env <- new.env(parent=environment(run_true_x_pilot))
  env$.true_x_execute_task <- function(task,plan,root,records) {
    calls$n <- calls$n+1L
    if(calls$fail && calls$n==2L) stop("injected software error; not statistical nonrejection")
    list(test_only=TRUE,unit_test_mock=TRUE,new_baseline_rows=0L)
  }
  runner <- run_true_x_pilot; environment(runner) <- env
  root <- file.path(scratch,"error_resume")
  check(fails(runner(plan,root)),"software error stops")
  partial <- read_true_x_pilot(root)
  check(partial$manifest$status=="incomplete_execution" && sum(partial$records$status=="completed")==1L &&
        sum(partial$records$status=="failed")==1L && sum(partial$records$status=="not_started")==16L,
        "all requested slots retained")
  snapshot <- readRDS(list.files(file.path(root,"failures"),full.names=TRUE)[1L])
  check(!snapshot$statistical_decision_assigned && length(snapshot$calls)>0L &&
        grepl("software error",snapshot$error),"error snapshot and no statistical decision")
  first <- partial$records$checkpoint_md5[1L]
  calls$fail <- FALSE
  done <- runner(plan,root,resume=TRUE)
  check(done$manifest$status=="completed" && all(done$records$status=="completed") &&
        calls$n==19L,"original task resumes; completed task skipped")
  check(first==done$records$checkpoint_md5[1L] && done$records$attempts[1L]==1L &&
        done$records$attempts[2L]==2L,"completed bytes and retry ledger preserved")
  before <- calls$n;again <- runner(plan,root,resume=TRUE)
  check(calls$n==before && identical(again$records,done$records),"completed resume zero executions")
  bad <- plan;bad$config$xi <- .25
  check(fails(runner(resign(bad),root,resume=TRUE)) && calls$n==before,"different frozen config cannot resume")
  different <- prepare_true_x_pilot(master_seed=20261104L,source_files=src)
  check(fails(runner(different,root,resume=TRUE)) && calls$n==before,"different valid plan cannot join resume")
  writeLines("# source changed",src)
  check(fails(runner(plan,root,resume=TRUE)),"source drift before task")
  writeLines("# deterministic mocked tests",src)
  unit <- file.path(scratch,"input.txt");writeLines("original",unit)
  bad <- plan;bad$input_fingerprints <- trial_batch_source_fingerprints(c(plan$input_fingerprints$path,unit));bad <- resign(bad)
  check(isTRUE(.validate_true_x_plan(bad)),"extra immutable unit input initially valid")
  writeLines("modified",unit)
  check(fails(.validate_true_x_plan(bad)),"input drift before task")
  secondroot <- file.path(scratch,"progress_resume")
  check(fails(runner(plan,secondroot,progress=function(...)stop("intentional checkpoint interruption"))),"checkpoint interruption")
  progress <- read_true_x_pilot(secondroot)
  check(progress$manifest$status=="incomplete_execution" && sum(progress$records$status=="completed")==1L,
        "progress interruption preserves completed task")
  snap <- readRDS(list.files(file.path(secondroot,"failures"),full.names=TRUE)[1L])
  check(snap$completed_checkpoint_preserved && !snap$statistical_decision_assigned,"progress error saved")
  recovered <- runner(plan,secondroot,resume=TRUE)
  check(all(recovered$records$status=="completed") && recovered$records$attempts[1L]==1L &&
        recovered$records$checkpoint_md5[1L]==progress$records$checkpoint_md5[1L],"progress resume no redraw")
  path <- file.path(secondroot,recovered$records$relative_path[1L]);unlink(path)
  before <- calls$n
  check(fails(runner(plan,secondroot,resume=TRUE)) && calls$n==before,"missing completed bank stops before generation")
  path <- file.path(root,done$records$relative_path[1L]);art <- readRDS(path);art$value$modified <- TRUE;saveRDS(art,path)
  check(fails(runner(plan,root,resume=TRUE)) && calls$n==before,"modified completed bank rejected")
  production_loaders <- c("R/load_design.R","R/load_calibration.R","R/load_validation.R")
  production_loaders <- production_loaders[file.exists(production_loaders)]
  check(all(vapply(production_loaders,function(p)!any(grepl("true_x|prediction_pilot",readLines(p),fixed=FALSE)),logical(1))),
        "experimental loader absent from production")
  check(!any(c("override","test_runner","force") %in% names(formals(run_true_x_pilot))),"no public override")
  cat("true-X controller checks:",checks,"; actual generated banks/trials: 0.\n")
  invisible(checks)
}
if(sys.nframe()==0L) run_true_x_controller_tests()
