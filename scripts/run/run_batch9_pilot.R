# Authorized 36-bank planning-only pilot; no patient/outcome/Stage 2 generation.
source("R/load_prediction_pilot.R")
args <- commandArgs(trailingOnly=TRUE)
if(!length(args)||length(args)>2L||(length(args)==2L&&args[2L]!="resume")) stop("Use NEW_ROOT [resume].")
root <- args[1L];resume <- length(args)==2L
plan <- if(resume)readRDS(file.path(root,"plan.rds"))else prepare_prediction_pilot()
result <- run_prediction_pilot(plan,root,resume=resume,progress=function(records,task) {
  cat("Prediction bank",sum(records$status=="completed"),"/ 36 :",task$task_id,"\n");flush.console()
})
writeLines(capture.output(sessionInfo()),file.path(result$output_dir,"session_info.txt"))
cat("Batch9 completed; planning only; zero Stage2/calibration/validation.\n")
