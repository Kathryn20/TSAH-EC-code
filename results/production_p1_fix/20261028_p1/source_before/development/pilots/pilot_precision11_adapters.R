# Isolated Batch 11 budget adapters only. Manuscript 3862145 Sections 5/6 and
# Supplement S3 statistical bodies, Normal RNG and whole-analysis fallback are
# reused unchanged; production/legacy pilot limits and bindings remain intact.

.precision11_prediction_runner <- function() {
  runner <- prediction_plan_bank
  pieces <- as.list(body(runner))
  original <- quote(if (config$B > 250L) stop("Prediction-pilot banks are capped at B=250."))
  replacement <- quote(if (config$B > 2000L) stop("Batch 11 prediction banks are capped at B=2000."))
  hit <- which(vapply(pieces,identical,logical(1),original))
  if(length(hit)!=1L) stop("Legacy prediction budget guard changed; adapter requires review.")
  pieces[[hit]] <- replacement
  body(runner) <- as.call(pieces)
  attr(runner,"precision11_guard_index") <- hit
  runner
}

# Purpose: generate one working-Normal maximum bank with a reused fixed fit.
# Input: baseline frames/config (B<=2000), registered stream, optional working fit.
# Output: original Batch 9 bank shape plus explicit isolated-adapter provenance.
precision11_plan_bank <- function(stage1,historical,config,stream,fit=NULL) {
  validate_prototype_config(config)
  if(config$B>2000L) stop("Batch 11 B cannot exceed 2000.")
  frozen <- prediction_freeze_provider(stage1,historical,config,"working",fit=fit)
  runner <- .precision11_prediction_runner()
  out <- runner(stage1,historical,config,stream,provider="working",prediction="normal",
                frozen_provider=frozen)
  out$precision11_adapter <- list(scope="isolated_conditional_numeric_pilot",
    cap=2000L,legacy_prediction_function="prediction_plan_bank",
    budget_guard_replacements=1L,statistical_body_and_rng_unchanged=TRUE,
    legacy_body_signature=.simulation_signature(body(prediction_plan_bank)))
  out
}

.precision11_bootstrap_budget <- function(x,name="B_boot") {
  if(!is.numeric(x)||is.complex(x)||!length(x)||any(!is.finite(x))||
     any(x!=floor(x))||any(x<2L|x>2000L)) {
    stop(name," must contain integer Batch 11 budgets in [2,2000].",call.=FALSE)
  }
  as.integer(x)
}

# Private lexical copies resolve only the cap validator differently. No body of
# bank creation, validity checking, prefix selection or analysis is rewritten.
.precision11_bootstrap_environment <- function() {
  env <- new.env(parent=environment(pilot_analyze_bootstrap_prefixes))
  env$.pilot_bootstrap_budget <- .precision11_bootstrap_budget
  for(name in c(".validate_pilot_bootstrap_bank","pilot_bootstrap_bank",
                "pilot_bootstrap_bank_prefix","pilot_analyze_bootstrap_prefixes")) {
    fn <- get(name,envir=environment(pilot_analyze_bootstrap_prefixes),inherits=TRUE)
    environment(fn) <- env
    assign(name,fn,envir=env)
  }
  env
}

# Purpose: recover a saved maximum bootstrap bank's exact nested prefix.
# Input: original sealed bank and B_boot<=2000; output: unchanged validity/SE shape.
precision11_bootstrap_bank_prefix <- function(bank,B_boot) {
  .precision11_bootstrap_environment()$pilot_bootstrap_bank_prefix(bank,B_boot)
}

# Purpose: evaluate all fixed budgets on one immutable completed data package.
# Inputs: final E/CC, locked EC, original config/review and independent branch streams.
# Output: original analyses/banks/indices/requests, with adapter source provenance.
# The first statistical failure remains in its bank; larger prefixes use the
# unchanged whole-analysis CC-only fallback, without replacement or valid-only SE.
precision11_bootstrap_prefixes <- function(trial,locked_ec,config,streams,
    budgets=c(250L,500L,1000L,2000L),ec_eligible=TRUE,final_review=NULL,audit=NULL) {
  env <- .precision11_bootstrap_environment()
  out <- env$pilot_analyze_bootstrap_prefixes(trial,locked_ec,config,streams,budgets,
    ec_eligible=ec_eligible,final_review=final_review,audit=audit)
  out$legacy_integrity_signature <- out$integrity_signature
  out$integrity_signature <- NULL
  out$precision11_adapter <- list(scope="isolated_conditional_numeric_pilot",cap=2000L,
    legacy_validator=".pilot_bootstrap_budget",legacy_cap=500L,
    unchanged_bodies=c(".validate_pilot_bootstrap_bank","pilot_bootstrap_bank",
      "pilot_bootstrap_bank_prefix","pilot_analyze_bootstrap_prefixes"),
    statistical_body_and_rng_unchanged=TRUE,
    adapter_source_fingerprint=data.frame(path="development/pilots/pilot_precision11_adapters.R",
      md5=unname(tools::md5sum("development/pilots/pilot_precision11_adapters.R"))))
  out$integrity_signature <- .pilot_bootstrap_hash(out)
  out
}
