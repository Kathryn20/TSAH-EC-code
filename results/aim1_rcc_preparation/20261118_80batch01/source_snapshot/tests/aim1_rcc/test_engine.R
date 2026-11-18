# Metadata-only tests. No patient generation, component streams or bootstrap.
source("R/simulation/aim1_rcc_engine.R")
stopifnot(requireNamespace("tsahec", quietly = TRUE))
ns <- asNamespace("tsahec")
before_rng <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) .Random.seed else NULL
before <- lapply(c(".production_budget", ".aim1_read_validated_handoff",
  "prepare_aim1_plan", "validate_aim1_plan", "run_aim1_replicate"), function(name) {
    f <- get(name, ns); list(body = body(f), environment = environment(f))
  })
reject <- function(expr) stopifnot(inherits(tryCatch(force(expr), error = identity), "error"))
expected <- list(n_S = 70L, x = 42L, n_H = 300L, M = 155L, B = 1000L, B_boot = 1000L)
root <- tempfile("aim1-rcc-authority-unit-"); dir.create(root)
workflow <- file.path(root, "workflow"); dir.create(workflow)
cfg <- list(validation_review_dir = root, validation_dir = workflow, expected = expected)
reject(.aim1_rcc_load_engine(cfg, .aim1_rcc_engine_file))
cat("PASS: unfinished validation stops before amendment loading or scheduling.\n")

status <- list(classification = "passing", mode = "formal_validation", test_only = FALSE,
  execution_complete = TRUE, requested_trials = 8000L, completed_trials = 8000L,
  formal_trial_executions = 8000L)
write_status <- function(value) for (name in c("classification.json", "validation_status.json")) {
  jsonlite::write_json(value, file.path(workflow, name), auto_unbox = TRUE)
}
for (field in c("classification", "test_only", "execution_complete", "completed_trials")) {
  bad <- status
  bad[[field]] <- switch(field, classification = "inconclusive", test_only = TRUE,
    execution_complete = FALSE, completed_trials = 7999L)
  write_status(bad)
  reject(.aim1_rcc_load_engine(cfg, .aim1_rcc_engine_file))
}
write_status(status)
reject(.aim1_rcc_registry_files(root))
dir.create(file.path(root, "rng_registry"))
reject(.aim1_rcc_registry_files(root))
dir.create(file.path(root, "rng_registry", "source_0001"))
registry_file <- file.path(root, "rng_registry", "source_0001", "rng_schedule.csv")
writeLines(c("rng_state", "unit_test_metadata_only"), registry_file)
writeLines("not a registered schedule", file.path(root, "rng_registry", "registry_sources.csv"))
stopifnot(identical(.aim1_rcc_registry_files(root), normalizePath(registry_file)))
cat("PASS: original registry required; exact canonical schedule list retained without reading states.\n")
reject(.aim1_rcc_load_engine(cfg, .aim1_rcc_engine_file)) # missing signed amendment
bad <- cfg; bad$expected$M <- 156L
reject(.aim1_rcc_load_engine(bad, .aim1_rcc_engine_file))
cat("PASS: debug, incomplete/nonpassing, wrong-profile and missing-authority cases rejected.\n")

# Reuse the existing exact amendment's pure dummy-namespace contract suite.
# Its public loader still rejects the synthetic producer/evidence artifacts.
fixture <- new.env(parent = globalenv())
sys.source(paste0("exports/TSAH-EC-RCC-b5ae76e/aim2_validation_R4000/",
  "aim2-validation-R4000-b5ae76e-rccfix2/tests/adapter_checks.R"), envir = fixture)
unit_workflow <- file.path(fixture$review, "workflow")
dir.create(unit_workflow)
authority_file <- file.path(unit_workflow, "unit_authority.txt")
writeLines("test_only metadata, no actual validation records", authority_file)
handoff <- list(receipt = list(workflow_dir = normalizePath(unit_workflow),
  test_only = TRUE, schema = "unit_test_not_a_formal_handoff"),
  prior_states = character(), reserved_seeds = c(1L, 2L))
engine <- .aim1_rcc_compose_engine(ns, fixture$engine_direct, handoff,
  .aim1_rcc_engine_file, authority_file, registry_file)
stopifnot(environmentIsLocked(engine),
  identical(engine$.aim1_rcc_prior_files, normalizePath(registry_file)),
  identical(get(".production_budget", engine, inherits = TRUE)(list(R = 4000L, B = 1000L, B_boot = 1000L), TRUE, "validation"),
    list(R = 4000L, B = 1000L, B_boot = 1000L)),
  identical(engine$.aim1_read_validated_handoff(unit_workflow), handoff))
for (name in c("prepare_aim1_plan", "validate_aim1_plan", "run_aim1_replicate")) {
  stopifnot(identical(body(engine[[name]]), body(ns[[name]])),
    identical(formals(engine[[name]]), formals(ns[[name]])),
    identical(environment(engine[[name]]), engine))
}
for (name in c(".aim1_build_packet", ".aim1_conduct_all", "aim1_make_outcome_bank",
  "aim1_apply_outcomes", "analyze_locked_stage2")) {
  stopifnot(identical(get(name, engine, inherits = TRUE), ns[[name]]))
}
cat("PASS: R4000 private dispatch and original Aim 1/scientific function bodies preserved.\n")

writeLines("changed test-only authority", authority_file)
reject(engine$.aim1_read_validated_handoff(unit_workflow))
reject(engine$.aim1_rcc_recheck())
test_file <- file.path(root, "fingerprint.txt"); writeLines("original", test_file)
calls <- 0L
hash <- .aim1_rcc_fingerprint_cache(function(paths) {
  calls <<- calls + 1L
  ns$.aim1_fingerprints(paths)
})
first <- hash(test_file); second <- hash(test_file)
stopifnot(identical(first, second), calls == 1L)
writeLines("changed contents and size", test_file)
reject(hash(test_file))
stopifnot(calls == 1L)
cat("PASS: cached authority/source drift stops; unchanged fingerprints are not rehashed.\n")

# A forged 'passing' JSON alone cannot enter the public authority path.
for (name in c("classification.json", "validation_status.json")) {
  jsonlite::write_json(status, file.path(unit_workflow, name), auto_unbox = TRUE)
}
module <- paste0("exports/TSAH-EC-RCC-b5ae76e/aim2_validation_R4000/",
  "aim2-validation-R4000-b5ae76e-rccfix2/budget_amendment.R")
stopifnot(file.copy(module, file.path(fixture$review, "budget_amendment.R")))
public_cfg <- list(validation_review_dir = fixture$review,
  validation_dir = unit_workflow, expected = expected)
dir.create(file.path(fixture$review, "rng_registry"))
stopifnot(file.copy(registry_file,
  file.path(fixture$review, "rng_registry", "rng_schedule.csv")))
reject(.aim1_rcc_load_engine(public_cfg, .aim1_rcc_engine_file))
cat("PASS: public loader rejects synthetic asserted-passing handoff through real evidence authority.\n")

for (i in seq_along(before)) {
  name <- c(".production_budget", ".aim1_read_validated_handoff", "prepare_aim1_plan",
    "validate_aim1_plan", "run_aim1_replicate")[[i]]
  stopifnot(identical(body(ns[[name]]), before[[i]]$body),
    identical(environment(ns[[name]]), before[[i]]$environment))
}
after_rng <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) .Random.seed else NULL
stopifnot(identical(before_rng, after_rng))
cat("PASS: installed namespace and caller RNG unchanged.\n")
cat("Patients, component streams, trials, bootstrap and Slurm executions: 0.\n")
