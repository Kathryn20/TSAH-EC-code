# Fixed authorized Batch10 actual workflow. Intentional pause after the first
# physical X bank proves checkpoint resume without adding any reference draws.
source("R/load_true_x_pilot.R")
root <- "results/batch10_pilot/20261027_batch10"
if(file.exists(root)) stop("Actual Batch10 workflow is one-time; use saved-plan resume, never a new pilot.")
started <- proc.time()[["elapsed"]]
sources <- sort(unique(c(list.files("R",pattern="\\.R$",full.names=TRUE),
  "scripts/run_batch10_pilot.R","scripts/run_batch10_debug_workflow.R",
  list.files("tests",pattern="true_x|batch10",full.names=TRUE))))
plan <- prepare_true_x_pilot(master_seed=20261103L,source_files=sources)
.prediction9_json(list(plan_signature=plan$plan_signature,master_seed=plan$master_seed,
  requested_tasks=plan$tasks,registered_streams=plan$rng_schedule,
  prior_rng_state_count=plan$prior_rng_state_count,budget=list(physical_X_banks=6L,
    physical_cohorts=1500L,baseline_rows=210000L,score_banks=12L,new_prefix_rows=36L,
    inherited_banks=36L,inherited_prefix_rows=108L),
  frozen_before_generation=TRUE,no_data_dependent_budget_expansion=TRUE),
  "results/batch10_verification/preexecution_budget.json")
pause_error <- tryCatch({
  run_true_x_pilot(plan,root,progress=function(records,task) {
    stop("Intentional Batch10 resume check after first completed physical X bank.")
  });NULL
},error=identity)
if(!inherits(pause_error,"error") || !grepl("Intentional Batch10 resume check",conditionMessage(pause_error),fixed=TRUE)) stop(pause_error)
partial <- read_true_x_pilot(root)
if(sum(partial$records$status=="completed")!=1L || any(partial$records$status=="failed")) stop("Unexpected interruption ledger.")
before <- partial$records
.batch4_rds(before,"results/batch10_verification/resume_partial_records.rds")
result <- run_true_x_pilot(readRDS(file.path(root,"plan.rds")),root,resume=TRUE,
  progress=function(records,task) {cat("true-X task",sum(records$status=="completed"),"/18:",task$task_id,"\n");flush.console()})
completed <- result$records
again <- run_true_x_pilot(readRDS(file.path(root,"plan.rds")),root,resume=TRUE)
if(!identical(completed,again$records) || !all(completed$attempts==1L) ||
   before$checkpoint_md5[1L]!=completed$checkpoint_md5[1L]) stop("Resume changed completed tasks or repeated work.")
.prediction9_json(list(intentional_pause=conditionMessage(pause_error),
  first_completed_hash_before=before$checkpoint_md5[1L],
  first_completed_hash_after=completed$checkpoint_md5[1L],
  all_task_attempts_one=all(completed$attempts==1L),
  completed_resume_records_identical=identical(completed,again$records),
  newly_executed_tasks_on_completed_resume=0L),"results/batch10_verification/resume_evidence.json")
summary_started <- proc.time()[["elapsed"]]
tables <- summarize_true_x_pilot(result)
.prediction9_json(list(task_runtime_sec=sum(completed$elapsed_sec),
  physical_X_runtime_sec=sum(completed$elapsed_sec[completed$kind=="x_bank"]),
  score_planning_runtime_sec=sum(completed$elapsed_sec[completed$kind=="score_bank"]),
  summary_runtime_sec=proc.time()[["elapsed"]]-summary_started,
  total_workflow_runtime_sec=proc.time()[["elapsed"]]-started,
  combined_prefix_rows=nrow(tables$planning_prefixes),
  combined_cohort_view_rows=nrow(tables$cohort_range_diagnostics)),file.path(root,"runtime.json"))
writeLines(capture.output(sessionInfo()),file.path(root,"session_info.txt"))
cat("Batch10 complete; physicalX6/cohorts1500/rows210000; scorebanks12; inheritedbanks36; prefixes144.\n")
cat("New outcomes/enrollment/Stage2/finalbootstrap/twostagetrials/calibration/validation: all0.\n")
