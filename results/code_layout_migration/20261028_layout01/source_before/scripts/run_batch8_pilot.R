# Exactly the authorized small fixed-input/conditional precision pilot.
# No mapping search, complete two-stage trial, formal calibration or validation.
source("R/load_precision_pilot.R")
args <- commandArgs(trailingOnly=TRUE)
if(!length(args)||length(args)>2L||(length(args)==2L&&args[2L]!="resume")) stop("Use NEW_ROOT [resume].")
root <- args[1L]; resume <- length(args)==2L
started <- proc.time()[["elapsed"]]
if(resume) plan <- readRDS(file.path(root,"plan.rds")) else {
  plan <- prepare_precision_pilot(master_seed=20261031L,
    source_files=sort(unique(c(list.files("R",pattern="\\.R$",full.names=TRUE),"scripts/run_batch8_pilot.R"))))
}
result <- run_precision_pilot(plan,root,resume=resume,progress=function(records,task) {
  cat("Precision task:",task$task_id,"; completed",sum(records$status=="completed"),"/",nrow(records),"\n")
  flush.console()
})
.pilot8_json(list(status="completed",requested_atomic_tasks=nrow(plan$tasks),
  completed_atomic_tasks=sum(result$records$status=="completed"),
  baseline_packets=2L,evaluation_rows=2000L,source_maximum_banks=12L,
  working_Stage2_executions=12L,fixed_B100_datasets=4L,bootstrap_numeric_jobs=12L,
  complete_two_stage_trials=0L,formal_calibration_trial_executions=0L,formal_validation_trial_executions=0L,
  oracle_in_final_analysis=FALSE,precision_certified=FALSE,
  elapsed_sec=proc.time()[["elapsed"]]-started,
  manuscript_commit=plan$manuscript_commit),file.path(result$output_dir,"driver_completion.json"))
writeLines(capture.output(sessionInfo()),file.path(result$output_dir,"session_info.txt"))
cat("Batch8 precision pilot completed; no formal calibration/validation.\n")
