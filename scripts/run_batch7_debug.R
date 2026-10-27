# Authorized Batch7 workflow: <=30 calibration handoff +10 independent fixture.
# No formal Monte Carlo execution, full-grid search, or adaptive budget change.
source("R/load_calibration.R")
source("R/load_validation.R")
args <- commandArgs(trailingOnly=TRUE)
if (!length(args) || length(args)>2L || (length(args)==2L && args[2L]!="resume")) stop("Use NEW_ROOT [resume].")
root <- .complete_audit_directory(args[1L], must_be_new=length(args)==1L)
resume <- length(args)==2L
started <- proc.time()[["elapsed"]]
if (!resume && !dir.create(root,recursive=TRUE)) stop("Cannot create new debug root.")
plain_json <- function(x,path) .batch4_atomic(path,function(tmp) jsonlite::write_json(
  x,tmp,pretty=TRUE,auto_unbox=TRUE,null="null",na="null",digits=16))
selection <- jsonlite::read_json("results/batch5_debug/20261026_batch5/selection.json",simplifyVector=TRUE)
readiness <- run_independent_validation(selection)
stopifnot(!readiness$ready,readiness$formal_trial_executions==0L,
  !readiness$streams_allocated,!readiness$patient_data_generated)
plain_json(readiness,file.path(root,"initial_formal_readiness.json"))
cal_plan_file <- file.path(root,"calibration_handoff_plan.rds")
if (resume) {
  search <- readRDS(cal_plan_file)
} else {
  previous <- readRDS("results/batch5_debug/20261026_batch5/search_spec.rds")
  search <- prepare_hybrid_calibration(previous$preparation,previous$base_design_spec,
    previous$scenarios,budget=list(R=5L,B=50L,B_boot=100L),master_seed=20261029L,
    calibration_id="batch7_calibration_handoff_debug_20261027",mode="calibration_handoff_debug",
    source_files=sort(unique(c(list.files("R",pattern="\\.R$",full.names=TRUE),
      "scripts/run_batch7_debug.R"))),prior_rng_schedule_files=.production_prior_rng_paths())
  saveRDS(search,cal_plan_file,version=3L)
}
stopifnot(sum(vapply(search$batches,function(z)nrow(z$tasks),integer(1)))<=30L)
cal <- run_hybrid_calibration(search,file.path(root,"calibration_handoff_debug"),resume=resume,
  progress=function(records,task) cat("Calibration handoff:",task$task_id,"\n"))
readiness <- run_independent_validation(cal$selection,calibration_evidence=cal$evidence)
stopifnot(!readiness$ready,readiness$formal_trial_executions==0L)
plain_json(readiness,file.path(root,"formal_readiness_after_debug.json"))
val_plan_file <- file.path(root,"fixture_validation_plan.rds")
if (resume) {
  plan <- readRDS(val_plan_file)
} else {
  bundle <- make_validation_debug_fixture()
  plan <- prepare_validation_debug(bundle,R=5L,master_seed=20261030L,
    validation_id="batch7_unselected_fixture_validation_debug_20261027",
    source_files=sort(unique(c(list.files("R",pattern="\\.R$",full.names=TRUE),
      "scripts/run_batch7_debug.R"))),prior_rng_schedule_files=.production_prior_rng_paths())
  saveRDS(plan,val_plan_file,version=3L)
}
stopifnot(nrow(plan$batch$tasks)==10L)
validation <- run_validation_debug(plan,file.path(root,"validation_handoff_debug"),resume=resume,
  progress=function(records,task) cat("Independent fixture:",task$task_id,"\n"))
stopifnot(nrow(cal$records)+nrow(validation$records)<=40L)
plain_json(list(status="completed",calibration_debug_requested=nrow(cal$records),
  validation_fixture_debug_requested=nrow(validation$records),
  new_random_trial_count=nrow(cal$records)+nrow(validation$records),
  calibration_evidence_status=cal$evidence$status,
  selected_candidate_id=cal$selection$selected_candidate_id,
  formal_readiness=readiness$status,validation_debug_classification=validation$classification$debug_classification,
  formal_validation_status="not_validated",formal_calibration_trial_executions=0L,
  formal_validation_trial_executions=0L,validation_fixture_is_calibration_winner=FALSE,
  elapsed_sec=proc.time()[["elapsed"]]-started,
  manuscript_commit=search$base_design_spec$manuscript_commit),file.path(root,"driver_completion.json"))
writeLines(capture.output(sessionInfo()),file.path(root,"session_info.txt"))
cat("Batch7 debug complete; formal calibration=0; formal validation=0.\n")
