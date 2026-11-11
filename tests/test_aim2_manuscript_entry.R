# Current user configuration and private dispatch contracts only. No patients,
# candidate search, bootstrap or formal execution is permitted in this test.
run_aim2_manuscript_entry_tests <- function() {
  source('user/aim2_calibration.R', local=FALSE)
  .aim2_calibration_load()
  checks <- 0L
  check <- function(ok,label) { checks <<- checks+1L; if (!isTRUE(ok)) stop(label) }
  rejects <- function(expr,label) check(inherits(tryCatch(force(expr),error=identity),'error'),label)
  set.seed(701110L); rng <- .Random.seed; kind <- RNGkind()
  scratch <- tempfile('aim2-manuscript-entry-');dir.create(scratch)
  on.exit(unlink(scratch,recursive=TRUE),add=TRUE)
  # These invalid requests stop before planning or any production preparation.
  loader <- .aim2_calibration_load
  guarded <- c('generate_stage1_cohort','generate_stage2_baselines',
    'make_stage2_reservoir','make_production_component_streams',
    'prepare_hybrid_calibration','simulate_complete_trial')
  saved <- setNames(lapply(guarded,get,envir=.GlobalEnv),guarded)
  calls <- 0L
  guard <- function(...) { calls <<- calls+1L;stop('outside pure entry test') }
  guarded_loader <- function(debug = TRUE) { loader(debug = debug);for(n in guarded) assign(n,guard,.GlobalEnv) }
  assign('.aim2_calibration_load',guarded_loader,.GlobalEnv)
  on.exit({assign('.aim2_calibration_load',loader,.GlobalEnv);for(n in guarded) assign(n,saved[[n]],.GlobalEnv)},add=TRUE)
  cfg <- aim2_calibration_config(file.path(scratch,'no-output'),seed=1L)
  check(isTRUE(.production_require_source_coverage(
    trial_batch_source_fingerprints(.aim2_calibration_sources(debug=FALSE)))),
    'the formal user manifest covers all producer and validation qualification sources')
  check(!any(startsWith(.aim2_calibration_sources(debug=FALSE),'development/')),
    'formal user sources exclude development controllers')
  rejects(prepare_aim2_calibration(cfg,mode='formal_calibration'),'debug budget cannot enter formal mode')
  cfg$R_calibration<-2000L;cfg$B<-1000L;cfg$B_boot<-1000L
  for (change in list(list(M_range=100:200),list(theta_U_grid=c(.50,.80)),
                      list(n_H=230L),list(manuscript_commit='386214537f8dac33967dbc7576053ab533f0e262'))) {
    bad<-cfg;bad[names(change)]<-change
    rejects(prepare_aim2_calibration(bad,mode='formal_calibration'),'changed current formal profile stops')
  }
  check(!dir.exists(cfg$output_dir)&&calls==0L,'formal input failures allocate no trial work')
  assign('.aim2_calibration_load',loader,.GlobalEnv)
  for(n in guarded) assign(n,saved[[n]],.GlobalEnv)

  # Private mocks exercise routing only. Their unit schemas/test_only flags are
  # rejected by the real public producer and no executable plan is written.
  scope <- new.env(parent=.GlobalEnv)
  unit_plan <- list(schema='unit_test_not_a_calibration_plan',mode='formal_calibration',test_only=FALSE,
    plan_signature='unit-not-evidence',input=cfg,preparation=list(schema='unit_test_only'),
    scenarios=list(H0=list(unit_test=TRUE),H1=list(unit_test=TRUE)),
    source_fingerprints=data.frame(path=character(),md5=character()),
    prior_rng_sources=data.frame(path=character(),md5=character()))
  scope$.aim2_calibration_load<-function(...) invisible(NULL)
  scope$.aim2_calibration_plan<-function(...) unit_plan
  scope$.aim2_calibration_path<-function(...) scratch
  scope$.aim2_calibration_output<-function(plan,raw) {
    stopifnot(isTRUE(raw$test_only),isTRUE(raw$unit_test))
    list(test_only=TRUE,unit_test=TRUE,formal_trials=0L)
  }
  dispatch_calls<-character()
  scope$prepare_hybrid_calibration<-function(preparation,design_spec,scenarios,budget,...) {
    dispatch_calls<<-c(dispatch_calls,'prepare_formal')
    stopifnot(identical(budget,list(R=2000L,B=1000L,B_boot=1000L)),identical(design_spec$test_only,FALSE))
    list(schema='unit_only_search',test_only=TRUE,unit_test=TRUE)
  }
  scope$run_hybrid_calibration<-function(search,output_dir,resume,progress) {
    dispatch_calls<<-c(dispatch_calls,'run_formal')
    stopifnot(isTRUE(search$unit_test),!resume)
    list(test_only=TRUE,unit_test=TRUE)
  }
  scope$prepare_hybrid_calibration_debug<-function(...) {dispatch_calls<<-c(dispatch_calls,'prepare_debug');list(unit_test=TRUE,test_only=TRUE)}
  scope$run_hybrid_calibration_debug<-function(...) {dispatch_calls<<-c(dispatch_calls,'run_debug');list(unit_test=TRUE,test_only=TRUE)}
  run<-run_aim2_calibration;environment(run)<-scope
  result<-run(scratch)
  check(identical(dispatch_calls,c('prepare_formal','run_formal'))&&result$formal_trials==0L,
        'explicit formal mode routes only to the production producer/runner in a private unit scope')
  check(!length(list.files(scratch,recursive=TRUE)),'private route writes no executable plan or evidence')
  rejects(.aim2_calibration_output(list(mode='formal_calibration'),
    list(search=list(mode='calibration_debug',test_only=TRUE,unit_test=TRUE),evidence=list(test_only=TRUE))),
    'formal output rejects debug or unit evidence before saving result flags')
  unit_plan$mode<-'local_debug';unit_plan$test_only<-TRUE;dispatch_calls<-character()
  result<-run(scratch)
  check(identical(dispatch_calls,c('prepare_debug','run_debug'))&&result$test_only,'debug default keeps its own controller')
  # The historical producer must not turn an empty reference shortlist into a
  # completed hybrid comparison with no eligible candidate.
  empty<-list(preparation=list(config=list(c0=.05,c1=.80),shortlist_ids=character(),candidate_table=data.frame()),
    mode='formal_calibration',unit_test=TRUE,test_only=TRUE,calibration_id='unit_empty',search_signature='unit')
  selection<-.handoff_selection(empty,data.frame(),TRUE)$selection
  check(identical(selection$status,'no_candidate_advanced')&&is.null(selection$selected_candidate_id)&&selection$test_only,
        'empty shortlist keeps its distinct status and a genuine null winner')
  check(identical(prepare_simulation_scenario()$n_H,300L),'standalone scenario default now matches current historical pool')
  check(identical(.Random.seed,rng)&&identical(RNGkind(),kind)&&calls==0L,'all checks preserve RNG with no guarded work')
  cat('PASS: current Aim2 user-entry checks:',checks,'; no candidate search, patients, bootstrap or formal execution.\n')
}
if(sys.nframe()==0L)run_aim2_manuscript_entry_tests()
