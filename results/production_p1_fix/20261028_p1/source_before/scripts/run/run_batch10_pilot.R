# Authorized 6 physical X banks / 12 score-planning views. No Stage 2 or outcomes.
source("R/load_true_x_pilot.R")
args <- commandArgs(trailingOnly=TRUE)
if(!length(args)||length(args)>2L||(length(args)==2L&&args[2L]!="resume")) stop("Use NEW_ROOT [resume].")
root <- args[1L]; resume <- length(args)==2L
plan <- if(resume) readRDS(file.path(root,"plan.rds")) else prepare_true_x_pilot()
result <- run_true_x_pilot(plan,root,resume=resume,progress=function(records,task) {
  cat("true-X task",sum(records$status=="completed"),"/18:",task$task_id,"\n");flush.console()
})
summarize_true_x_pilot(result)
writeLines(capture.output(sessionInfo()),file.path(root,"session_info.txt"))
cat("Batch10 complete: planning only; Stage2/bootstrap/calibration/validation = 0.\n")
