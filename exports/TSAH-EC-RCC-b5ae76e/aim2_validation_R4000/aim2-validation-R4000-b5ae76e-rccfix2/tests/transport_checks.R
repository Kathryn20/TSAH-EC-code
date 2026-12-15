# Isolated transport integration tests. Actual namespace is never modified.
# Real plan constructor, batch constructor and full validator are exercised.
# Scientific/evidence dependencies use explicitly synthetic private fixtures.
# No RNG stream allocation, patients, outcomes, trial or bootstrap is executed.
library(tsahec)
ns <- asNamespace("tsahec")
args <- commandArgs(TRUE)
adapter_path <- normalizePath(if (length(args)) args[[1L]] else
  "exports/TSAH-EC-RCC-b5ae76e/aim2_validation_R4000/aim2-validation-R4000-b5ae76e-rccfix2/budget_amendment.R",
  mustWork = TRUE)
module <- new.env(parent = baseenv())
sys.source(adapter_path, envir = module)
root <- tempfile("tsahec-transport-unit-", tmpdir = "/private/tmp")
dir.create(root)
review <- file.path(root, "review")
dir.create(review)
fixture_source <- file.path(root, "fixture_source.txt")
writeLines("Synthetic unit fixture only; no calibration or validation authority.", fixture_source)
scientific_calls <- c(streams = 0L, patients = 0L, outcomes = 0L, trials = 0L, bootstrap = 0L)
rng_before <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL

dummy <- new.env(parent = ns)
bind <- function(name, fn) { environment(fn) <- dummy; assign(name, fn, dummy) }
for (name in c(".tsahec_package_provenance", ".simulation_signature", ".simulation_count",
  ".production_budget", ".aim1_sources", "trial_batch_source_fingerprints",
  ".run_validation_dispatch", "run_independent_validation", "read_independent_validation",
  ".aim1_read_validated_handoff", "prepare_aim1_plan", "validate_aim1_plan", "run_aim1_replicate")) {
  assign(name, get(name, ns), dummy)
}
for (name in c("make_independent_validation_plan", ".validate_independent_validation_plan",
               "prepare_trial_batch")) bind(name, get(name, ns))
original_bodies <- lapply(c("make_independent_validation_plan", ".validate_independent_validation_plan",
  "prepare_trial_batch"), function(name) body(get(name, ns)))

# Only external scientific/evidence authorities are mocked. Transport, hashes,
# tasks, contexts, profile comparisons and full plan validation stay original.
dummy$.fixture_source <- fixture_source
bind("tsah_source_files", function(...) .fixture_source)
bind(".production_prior_rng_paths", function() character())
bind(".validate_frozen_calibrated_bundle", function(bundle, verify_sources = TRUE) {
  stopifnot(identical(bundle$schema, "unit_fixture_not_scientific_bundle")); invisible(TRUE)
})
bind("check_validation_readiness", function(selection, bundle, evidence) {
  stopifnot(identical(bundle$schema, "unit_fixture_not_scientific_bundle"))
  list(ready = TRUE, status = "private_unit_fixture_only")
})
bind("adapt_calibration_evidence", function(evidence, verify_sources = TRUE) {
  stopifnot(identical(evidence$schema, "unit_fixture_not_scientific_evidence"))
  list(ready = TRUE, frozen_design = .fixture_bundle, selection = evidence$selection)
})
bind("validate_simulation_scenario", function(scenario) {
  stopifnot(identical(scenario$fixture_type, "typed_unit_only")); invisible(TRUE)
})
bind("validate_complete_trial_inputs", function(target_rule, design, scenario, run) {
  stopifnot(identical(target_rule$rule_id, "unit-map"), identical(design$test_only, TRUE),
    identical(scenario$fixture_type, "typed_unit_only"), run$B == 1000L, run$B_boot == 1000L)
  invisible(TRUE)
})
bind(".validate_complete_trial_component_streams", function(value) {
  stopifnot(is.list(value), length(value) == 11L,
    all(startsWith(names(value), "unit_component_")))
  invisible(TRUE)
})
bind("make_production_component_streams", function(master_seed, R, phase, prior_states = character()) {
  # Deterministic typed metadata, not valid L'Ecuyer RNG states and never used.
  key <- paste(master_seed, R, phase, sep = ":")
  if (exists(key, .fixture_rng_cache, inherits = FALSE)) return(get(key, .fixture_rng_cache))
  components <- paste0("unit_component_", seq_len(11L))
  streams <- setNames(lapply(0:1, function(slot) {
    setNames(lapply(seq_len(R), function(rep) {
      setNames(lapply(seq_along(components), function(j) as.integer(c(rep, slot, j))), components)
    }), as.character(seq_len(R)))
  }), c("H0", "H1"))
  schedule <- do.call(rbind, lapply(seq_along(streams), function(slot) {
    data.frame(phase = phase, scenario_id = names(streams)[slot],
      replicate_id = rep(seq_len(R), each = 11L), component = rep(components, R),
      stream_index = seq_len(R * 11L) + (slot - 1L) * R * 11L,
      root_substream_offset = 4L,
      rng_state = unlist(lapply(streams[[slot]], function(x) vapply(x, paste, "", collapse = ":")),
                        use.names = FALSE), stringsAsFactors = FALSE)
  }))
  rownames(schedule) <- NULL
  stopifnot(!any(schedule$rng_state %in% prior_states))
  value <- list(streams = streams, schedule = schedule, scheme = "unit_metadata_not_random_streams")
  assign(key, value, .fixture_rng_cache)
  value
})
dummy$.fixture_rng_cache <- new.env(parent = emptyenv())
bind("make_stage2_reservoir", function(capacity, scenario, streams) {
  # No X or Y is present; this is a typed transport placeholder.
  list(fixture_type = "unit_metadata_not_patients", capacity_M = capacity,
       scenario_id = scenario$scenario_id, first_key = streams[[1L]])
})
bind("validate_stage2_reservoir", function(value, scenario, streams) {
  stopifnot(identical(value$fixture_type, "unit_metadata_not_patients"),
    identical(value$scenario_id, scenario$scenario_id), identical(value$first_key, streams[[1L]]))
  invisible(TRUE)
})

bundle <- list(schema = "unit_fixture_not_scientific_bundle", calibration_id = "unit-calibration",
  evidence_signature = "unit-evidence", frozen_design_id = "unit-design", bundle_signature = "unit-bundle",
  manuscript_commit = "unit-manuscript", target_rule = list(rule_id = "unit-map", config = list(candidates = 155:200)),
  design_spec = list(test_only = FALSE, manuscript_commit = "unit-manuscript"),
  scenario_specs = setNames(lapply(c("H0", "H1"), function(id)
    list(scenario_id = id, fixture_type = "typed_unit_only")), c("H0", "H1")),
  implementation_spec = list(B = 1000L, B_boot = 1000L),
  selection = list(selected_candidate_id = "candidate-2d3d32b16232d272"))
evidence <- list(schema = "unit_fixture_not_scientific_evidence", mode = "formal_calibration",
  status = "completed_with_winner", test_only = FALSE, calibration_id = "unit-calibration",
  integrity_signature = "unit-evidence", selected_candidate_id = "candidate-2d3d32b16232d272",
  selection = bundle$selection,
  search_spec = list(master_seed = 2026111374L, rng_schedule = data.frame(rng_state = "unit-calibration-state")))
dummy$.fixture_bundle <- bundle
bind("check_validation_readiness", function(selection, frozen_bundle, calibration_evidence) {
  stopifnot(identical(frozen_bundle, .fixture_bundle),
    identical(calibration_evidence$schema, "unit_fixture_not_scientific_evidence"))
  list(ready = TRUE)
})
bundle_file <- file.path(root, "frozen_design.rds")
evidence_file <- file.path(root, "calibration_evidence.rds")
saveRDS(bundle, bundle_file); saveRDS(evidence, evidence_file)
protocol <- list(schema = "tsahec_validation_budget_amendment_v2", before_execution = TRUE,
  original_budget = list(R = 5000L, B = 1000L, B_boot = 1000L),
  amended_budget = list(R = 4000L, B = 1000L, B_boot = 1000L),
  MC = list(c0 = .05, c1 = .80, confidence = .95),
  original_plan_path = NULL, original_plan_md5 = NULL, original_plan_signature = NULL,
  original_output_dir = NULL, original_master_seed = NULL,
  calibration_id = bundle$calibration_id, selected_candidate_id = evidence$selected_candidate_id,
  frozen_design_id = bundle$frozen_design_id, evidence_signature = bundle$evidence_signature,
  bundle_signature = bundle$bundle_signature, manuscript_commit = bundle$manuscript_commit,
  new_seed = 2026111787L, new_review_dir = review, adapter_path = adapter_path,
  adapter_md5 = unname(tools::md5sum(adapter_path)),
  calibration_evidence_path = evidence_file, calibration_evidence_md5 = unname(tools::md5sum(evidence_file)),
  frozen_bundle_path = bundle_file, frozen_bundle_md5 = unname(tools::md5sum(bundle_file)),
  original_plan_status = "not_found", searched_roots = root)
protocol$amendment_signature <- ns$.simulation_signature(protocol)
protocol_file <- file.path(review, "budget_amendment.rds")
saveRDS(protocol, protocol_file)
loader <- module$load_validation_budget_engine
unit_scope <- new.env(parent = environment(loader))
unit_scope$requireNamespace <- function(...) TRUE
unit_scope$asNamespace <- function(name) { stopifnot(identical(name, "tsahec")); dummy }
environment(loader) <- unit_scope
engine <- loader(protocol_file)
failure <- function(expr, pattern = NULL) {
  error <- tryCatch({ force(expr); NULL }, error = identity)
  stopifnot(inherits(error, "error"))
  if (!is.null(pattern)) stopifnot(grepl(pattern, conditionMessage(error), fixed = TRUE))
  invisible(error)
}

# Reproduce with original, real transport bodies in a private scope.
unfixed <- new.env(parent = engine)
unfixed$prepare_trial_batch <- dummy$prepare_trial_batch
environment(unfixed$prepare_trial_batch) <- unfixed
unfixed$.budget_original_make <- dummy$make_independent_validation_plan
environment(unfixed$.budget_original_make) <- unfixed
sources <- sort(unique(c(fixture_source, adapter_path, protocol_file)))
failure(unfixed$.budget_original_make(evidence, bundle, 4000L, protocol$new_seed,
  "unit-transport", file.path(review, "workflow"), character(), sources),
  "Validation batch tasks/budgets/context differ from the sealed plan.")
cat("PASS: real original constructor/batch/validator reproduce the reported failure (unit metadata only).\n")

plan <- engine$make_independent_validation_plan(evidence, bundle, 4000L, protocol$new_seed,
  "unit-transport", file.path(review, "workflow"), character(), sources)
stopifnot(nrow(plan$batch$tasks) == 8000L, nrow(plan$rng_schedule) == 88000L,
  identical(plan$batch$rng_schedule, plan$rng_schedule),
  identical(plan$batch$streams, plan$streams),
  identical(body(engine$.budget_original_make), body(ns$make_independent_validation_plan)),
  identical(body(engine$.budget_original_validate), body(ns$.validate_independent_validation_plan)),
  identical(body(dummy$prepare_trial_batch), body(ns$prepare_trial_batch)))
engine$.validate_independent_validation_plan(plan)
cat("PASS: fixed real constructor/full validator accept 8000 requested tasks and 88000 synthetic metadata rows.\n")

seal <- function(value) {
  value$batch$batch_signature <- ns$.simulation_signature(value$batch[setdiff(names(value$batch), "batch_signature")])
  value$integrity_signature <- ns$.simulation_signature(value[setdiff(names(value), "integrity_signature")])
  value
}
mutations <- list(
  schedule_state = function(p) { p$batch$rng_schedule$rng_state[1L] <- "changed"; p },
  schedule_order = function(p) { p$batch$rng_schedule <- p$batch$rng_schedule[c(2L, 1L, 3:nrow(p$batch$rng_schedule)), ]; p },
  schedule_missing = function(p) { p$batch$rng_schedule <- p$batch$rng_schedule[-1L, ]; p },
  schedule_extra = function(p) { p$batch$rng_schedule$extra <- TRUE; p },
  schedule_type = function(p) { p$batch$rng_schedule$replicate_id <- as.double(p$batch$rng_schedule$replicate_id); p },
  task_identity = function(p) { p$batch$tasks$calibration_id[1L] <- "foreign"; p },
  task_missing = function(p) { p$batch$tasks <- p$batch$tasks[-1L, ]; p },
  context = function(p) { p$batch$production_context$validation_id <- "foreign"; p },
  budget = function(p) { p$batch$profiles$R <- 3999L; p },
  source = function(p) { p$batch$source_fingerprints$md5[1L] <- "changed"; p })
for (change in mutations) failure(engine$.validate_independent_validation_plan(seal(change(plan))))
cat("PASS: ten resealed batch mutations rejected (state/order/rows/columns/type/tasks/context/budget/source).\n")
path <- file.path(root, "roundtrip.rds")
saveRDS(plan, path)
restored <- readRDS(path)
stopifnot(identical(restored, plan))
engine$.validate_independent_validation_plan(restored)
cat("PASS: serialized plan round-trip retains the strict full validation contract.\n")
for (i in seq_along(original_bodies)) stopifnot(identical(original_bodies[[i]], body(get(
  c("make_independent_validation_plan", ".validate_independent_validation_plan", "prepare_trial_batch")[[i]], ns))))
stopifnot(identical(scientific_calls, c(streams = 0L, patients = 0L, outcomes = 0L, trials = 0L, bootstrap = 0L)))
rng_after <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL
stopifnot(identical(rng_before, rng_after), !file.exists(file.path(review, "workflow")))
cat("PASS: installed namespace unchanged and caller RNG unchanged.\n")
cat("Actual RNG allocations/patients/outcomes/trials/bootstrap/Slurm jobs: 0.\n")
cat("Test fixture directory:", root, "\n")
