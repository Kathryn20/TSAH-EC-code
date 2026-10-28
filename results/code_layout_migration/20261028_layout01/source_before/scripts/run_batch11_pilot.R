# Explicit fixed-budget pilot only; source/criteria cannot change on resume.
source("R/load_precision11_pilot.R")
args <- commandArgs(trailingOnly=TRUE)
if(!length(args)||length(args)>2L||(length(args)==2L&&args[2L]!="resume"))stop("Use NEW_ROOT [resume].")
root <- args[1L];resume <- length(args)==2L
plan <- if(resume)readRDS(file.path(root,"plan.rds"))else prepare_precision11_pilot()
run <- run_precision11_pilot(plan,root,resume=resume,progress=function(records,task){
  cat("Precision11",sum(records$status=="completed"),"/86:",task$task_id,"\n");flush.console()
})
precision11_summarize(run)
writeLines(capture.output(sessionInfo()),file.path(root,"session_info.txt"))
