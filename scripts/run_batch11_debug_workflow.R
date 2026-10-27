# Authorized one-time physical run; one planned bootstrap checkpoint pause proves
# resume. No new draws are requested after the predeclared maximum banks.
source("R/load_precision11_pilot.R")
root <- "results/batch11_pilot/20261027_batch11"
if(file.exists(root))stop("Use the saved original plan to resume; do not create a duplicate Batch11 pilot.")
started <- proc.time()[["elapsed"]]
sources <- sort(unique(c(list.files("R",pattern="\\.R$",full.names=TRUE),
  "scripts/run_batch11_pilot.R","scripts/run_batch11_debug_workflow.R",
  list.files("tests",pattern="precision11|batch11",full.names=TRUE))))
plan <- prepare_precision11_pilot(master_seed=20261105L,source_files=sources)
.prediction9_json(list(plan_signature=plan$plan_signature,master_seed=plan$master_seed,
  tasks=plan$tasks,criteria=plan$criteria,rng_schedule=plan$rng_schedule,
  prior_rng_state_count=plan$prior_rng_state_count,frozen_before_generation=TRUE,
  counts=plan[c("new_baseline_packets","new_stage2_datasets","planning_banks","predictive_cohorts_max",
    "planning_prefixes","bootstrap_jobs","primary_bootstrap_draws_max","all_branch_attempted_draws_max","bootstrap_prefixes")]),
  "results/batch11_verification/preexecution_budget.json")
pause <- tryCatch({run_precision11_pilot(plan,root,progress=function(records,task){
  cat("Precision11",sum(records$status=="completed"),"/86:",task$task_id,"\n");flush.console()
  if(task$phase=="bootstrap")stop("Intentional Batch11 checkpoint pause after first completed bootstrap job.")
});NULL},error=identity)
if(!inherits(pause,"error")||!grepl("Intentional Batch11 checkpoint pause",conditionMessage(pause),fixed=TRUE))stop(pause)
partial <- read_precision11_pilot(root);before <- partial$records
if(sum(before$status=="completed")!=47L||any(before$status=="failed"))stop("Unexpected Batch11 interruption ledger.")
.batch4_rds(before,"results/batch11_verification/resume_partial_records.rds")
run <- run_precision11_pilot(readRDS(file.path(root,"plan.rds")),root,resume=TRUE,progress=function(records,task){
  cat("Precision11",sum(records$status=="completed"),"/86:",task$task_id,"\n");flush.console()
})
completed <- run$records;again <- run_precision11_pilot(readRDS(file.path(root,"plan.rds")),root,resume=TRUE)
if(!identical(completed,again$records)||!all(completed$attempts==1L)||
   !identical(before$checkpoint_md5[before$status=="completed"],completed$checkpoint_md5[before$status=="completed"]))stop("Completed tasks changed or reran.")
.prediction9_json(list(intentional_pause=conditionMessage(pause),completed_before_resume=47L,
  all_completed_hashes_preserved=TRUE,all_task_attempts_one=all(completed$attempts==1L),
  completed_resume_records_identical=identical(completed,again$records),newly_executed_tasks_on_completed_resume=0L),
  "results/batch11_verification/resume_evidence.json")
t <- proc.time()[["elapsed"]];tables <- precision11_summarize(run)
.prediction9_json(list(task_runtime_sec=sum(completed$elapsed_sec),
  task_runtime_by_phase=as.list(tapply(completed$elapsed_sec,completed$phase,sum)),
  summary_runtime_sec=proc.time()[["elapsed"]]-t,total_workflow_runtime_sec=proc.time()[["elapsed"]]-started),file.path(root,"runtime.json"))
writeLines(capture.output(sessionInfo()),file.path(root,"session_info.txt"))
cat("Batch11 completed: tasks86, conditional numerical pilot only; formal calibration/validation=0.\n")
