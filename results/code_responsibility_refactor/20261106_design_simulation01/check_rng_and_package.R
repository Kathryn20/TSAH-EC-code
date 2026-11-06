# State-only regression and package-helper fixtures. No patient/trial/bootstrap.
root <- normalizePath(getwd(), mustWork=TRUE)
audit <- file.path(root,"results/code_responsibility_refactor/20261106_design_simulation01")
snapshot <- file.path(audit,"source_before")
source("R/load_aim1.R") # establishes the existing dependency library only
load_definitions <- function(base) {
  env <- new.env(parent=globalenv())
  paths <- list.files(file.path(base,"R"),"\\.R$",recursive=TRUE,full.names=TRUE)
  for(path in paths) for(expr in parse(path,keep.source=FALSE)) {
    if(is.call(expr) && identical(expr[[1L]],as.name("<-")) &&
       is.symbol(expr[[2L]]) && is.call(expr[[3L]]) &&
       identical(expr[[3L]][[1L]],as.name("function"))) eval(expr,env)
  }
  env
}
old <- load_definitions(snapshot); current <- load_definitions(root)
seed <- 20261026L
caller_seed <- if(exists(".Random.seed",.GlobalEnv,inherits=FALSE)) .Random.seed else NULL
caller_kind <- RNGkind()
stopifnot(identical(old$make_complete_trial_streams(seed),current$make_complete_trial_streams(seed)))
old_batch <- old$make_trial_batch_streams(seed,"workflow","H1",2L)
new_batch <- current$make_trial_batch_streams(seed,"workflow","H1",2L)
stopifnot(identical(old_batch,new_batch))
old_prod <- old$make_production_component_streams(seed,2L,"calibration")
new_prod <- current$make_production_component_streams(seed,2L,"calibration")
stopifnot(identical(old_prod,new_prod))
spec <- list(n_S=68L,x=41L,M=140L,n_H=230L,scenario_ids=c("H0","H1"),
 settings=list(stable=list(lambda=.5,baseline_profile="stable")),
 methods=c("support","matching","planning_only","rct_only"),R=2L,B=100L,B_boot=100L,
 master_seed=2026110581L,manuscript_commit="f7494c47be9e8f1caee6365d8affeedfb35d93d6",
 output_dir=tempfile("not_executed_"),M_source="supplied_debug",kappa=.5,rho_min=.1,
 xi=.5,alpha_star=.05,p0=.45,p1=.60,prior_rng_schedule_files=character())
setwd(snapshot); old_plan <- old$prepare_aim1_plan(spec)
setwd(root); new_plan <- current$prepare_aim1_plan(spec)
stopifnot(identical(old_plan$streams,new_plan$streams),
 identical(old_plan$rng_schedule,new_plan$rng_schedule),identical(old_plan$tasks,new_plan$tasks),
 identical(old_plan$truths,new_plan$truths),!dir.exists(spec$output_dir))
# Run only a parsed pure helper from the build script, never its top-level staging.
expressions <- parse("scripts/package/stage_tsahec.R",keep.source=FALSE)
helper <- Filter(function(expr)is.call(expr)&&identical(expr[[1L]],as.name("<-"))&&
 identical(expr[[2L]],as.name("drop_definition")),as.list(expressions))
stopifnot(length(helper)==1L);scope<-new.env(parent=baseenv());eval(helper[[1L]],scope)
for(lines in list(c(".aim1_sources <- function() {","  character()","}","keep <- function() 1"),
                  c(".aim1_sources <- function() character()","keep <- function() 1"))) {
 result<-scope$drop_definition(lines,".aim1_sources")
 stopifnot(identical(result,"keep <- function() 1"))
}
for(path in c("scripts/package/stage_tsahec.R","scripts/package/installed_runtime.R")) parse(path)
stopifnot(identical(caller_kind,RNGkind()),
 identical(caller_seed,if(exists(".Random.seed",.GlobalEnv,inherits=FALSE)) .Random.seed else NULL))
saveRDS(list(single_complete_streams=11L,workflow_states=nrow(new_batch$schedule),
 production_states=nrow(new_prod$schedule),aim1_tasks=nrow(new_plan$tasks),
 aim1_states=nrow(new_plan$rng_schedule),all_state_comparisons_identical=TRUE,
 task_and_truth_comparison_identical=TRUE,output_not_created=TRUE,
 package_helper_cases=2L,package_staging=0L,patient_generations=0L,
 trial_executions=0L,predictive_draws=0L,bootstrap_executions=0L),
 file.path(audit,"rng_and_package_checks.rds"),version=3L)
cat("PASS: same-input complete/workflow/production/Aim1 named RNG states unchanged;\n")
cat("Aim1 task/truth unchanged; two pure package-adapter fixtures passed; no staging/patients/trials.\n")
