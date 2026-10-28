# Local mocked task execution only; no new baseline/prediction/bootstrap draws.
run_precision11_controller_tests <- function() {
  checks <- 0L
  check <- function(x,label){checks<<-checks+1L;if(!isTRUE(x))stop("precision11 controller: ",label)}
  fails <- function(expr)inherits(tryCatch({force(expr);NULL},error=identity),"error")
  resign <- function(x){x$plan_signature<-.simulation_signature(x[setdiff(names(x),"plan_signature")]);x}
  scratch <- tempfile("precision11-unit-");dir.create(scratch);on.exit(unlink(scratch,recursive=TRUE),add=TRUE)
  src <- file.path(scratch,"source.R");writeLines("# immutable unit source",src)
  plan <- prepare_precision11_pilot(source_files=src)
  check(nrow(plan$tasks)==86L&&identical(as.integer(table(factor(plan$tasks$phase,levels=c("packets","planning","stage2","bootstrap")))),c(2L,40L,4L,40L)),"fixed task budget")
  check(length(plan$streams)==142L&&nrow(plan$rng_schedule)==142L,"all142 namedcomponent states")
  check(!any(plan$rng_schedule$rng_state %in% .prediction9_prior_states(plan$prior_rng_sources$path)),"no prior state reuse")
  check(plan$predictive_cohorts_max==80000L&&plan$primary_bootstrap_draws_max==80000L&&
    plan$all_branch_attempted_draws_max==160000L,"hard prediction/bootstrap budgets")
  check(all(vapply(plan$inherited_datasets,function(d)d$original_B==100L,logical(1))),"olddata retainsB100 origin")
  check(plan$complete_two_stage_trials==0L&&plan$formal_calibration_executions==0L&&
    plan$formal_validation_executions==0L&&is.null(plan$winner),"no formaltrials/winner")
  for(k in c("B","B_boot","M","xi","rho_min")) {
    bad<-plan;bad$config_by_M[[1]][[k]]<-bad$config_by_M[[1]][[k]]+1
    check(fails(.validate_precision11_plan(resign(bad))),paste("altered scientificconfig",k))
  }
  bad<-plan;bad$criteria$bootstrap_relative_MCSE_max<-.1
  check(fails(.validate_precision11_plan(resign(bad))),"criterion drift refused")
  bad<-plan;bad$B_grid<-c(250L,500L,1000L,4000L)
  check(fails(.validate_precision11_plan(resign(bad))),"budget expansion refused")
  bad<-plan;bad$streams[[1]]<-parallel::nextRNGStream(bad$streams[[1]])
  check(fails(.validate_precision11_plan(resign(bad))),"RNG drift refused")
  bad<-plan;bad$inherited_packets$packet01$data$stage1$X1[1]<-1-bad$inherited_packets$packet01$data$stage1$X1[1]
  check(fails(.validate_precision11_plan(resign(bad))),"modified embeddedbaseline refused")
  bad<-plan;bad$inherited_datasets[[1]]$outcomes$trial$Y[1]<-1-bad$inherited_datasets[[1]]$outcomes$trial$Y[1]
  check(fails(.validate_precision11_plan(resign(bad))),"modified frozenoutcome refused")
  calls<-new.env(parent=emptyenv());calls$n<-0L;calls$fail<-TRUE
  env<-new.env(parent=environment(run_precision11_pilot))
  env$.precision11_execute_task<-function(task,plan,root,records){
    calls$n<-calls$n+1L
    if(calls$fail&&calls$n==2L)stop("mock software interruption")
    list(test_only=TRUE,actual_random_draws=0L,B_max=2000L,predictive_scores=rep(list(numeric()),2000L),branch_banks=list())
  }
  runner<-run_precision11_pilot;environment(runner)<-env
  path<-file.path(scratch,"error")
  check(fails(runner(plan,path)),"software failure stops")
  partial<-read_precision11_pilot(path)
  check(partial$manifest$status=="incomplete_execution"&&sum(partial$records$status=="completed")==1L&&
    sum(partial$records$status=="failed")==1L&&sum(partial$records$status=="not_started")==84L,"allrequested slots retained")
  snapshot<-readRDS(list.files(file.path(path,"failures"),full.names=TRUE)[1])
  check(!snapshot$statistical_decision_assigned&&length(snapshot$calls)>0L&&grepl("software",snapshot$error),"failure scene no statistical decision")
  calls$fail<-FALSE;done<-runner(plan,path,resume=TRUE)
  check(calls$n==87L&&all(done$records$status=="completed")&&done$records$attempts[1]==1L&&
    done$records$attempts[2]==2L,"same task resumes without completed reruns")
  check(done$records$checkpoint_md5[1]==partial$records$checkpoint_md5[1],"completed bytes unchanged")
  before<-calls$n;again<-runner(plan,path,resume=TRUE)
  check(calls$n==before&&identical(done$records,again$records),"completed resume zero executions")
  different<-prepare_precision11_pilot(master_seed=20261106L,source_files=src)
  check(fails(runner(different,path,resume=TRUE))&&calls$n==before,"differentvalidplan cannotmixresume")
  writeLines("# changedsource",src)
  check(fails(runner(plan,path,resume=TRUE))&&calls$n==before,"source drift stopsbeforetask")
  writeLines("# immutable unit source",src)
  progress_path<-file.path(scratch,"progress")
  check(fails(runner(plan,progress_path,progress=function(...)stop("intentional callback stop"))),"callbackerror stops aftercheckpoint")
  pp<-read_precision11_pilot(progress_path)
  check(pp$manifest$status=="incomplete_execution"&&sum(pp$records$status=="completed")==1L&&!any(pp$records$status=="failed"),"checkpointpreserved aftercallback")
  recovered<-runner(plan,progress_path,resume=TRUE)
  check(all(recovered$records$attempts==1L)&&pp$records$checkpoint_md5[1]==recovered$records$checkpoint_md5[1],"callbackresume no rerun")
  before<-calls$n;unlink(file.path(progress_path,recovered$records$relative_path[1]))
  check(fails(runner(plan,progress_path,resume=TRUE))&&calls$n==before,"missingcompleted artifact refused")
  changedpath<-file.path(path,done$records$relative_path[1]);a<-readRDS(changedpath);a$value$modified<-TRUE;saveRDS(a,changedpath)
  check(fails(runner(plan,path,resume=TRUE))&&calls$n==before,"modifiedcheckpoint refused")
  for(p in c("R/load_design.R","R/load_calibration.R","R/load_validation.R")) {
    check(!any(grepl("precision11",readLines(p),fixed=TRUE)),paste("isolatedloader",p))
  }
  check(!any(c("override","force","test_runner") %in% names(formals(run_precision11_pilot))),"no publicoverride")
  cat("precision11 controller checks:",checks,"; actual random draw count0.\n");invisible(checks)
}
