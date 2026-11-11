# Pure signature arithmetic and private unit dispatch. All records below are
# constructed fixtures, never generated patients, trials or calibration evidence.
source("R/common/runtime_support.R")
source("R/simulation/simulation_data.R")
source("R/simulation/simulation_audit.R")
source("R/simulation/simulation_replicates.R")
source("R/calibration/calibration_handoff.R")

local({
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Context-signature check failed: ", label, call. = FALSE)
  }
  set.seed(710071L)
  caller_rng <- .Random.seed
  original_signature <- .simulation_signature
  root <- tempfile("context-cache-unit-")
  stopifnot(dir.create(root))
  on.exit(unlink(root, recursive = TRUE), add = TRUE)
  context <- list(schema = "unit_test_context_only", purpose = "calibration",
    mode = "calibration_handoff_debug", test_only = TRUE,
    shared_reservoirs = list(synthetic_marker = 1:3), streams = list(),
    rng_schedule = data.frame(rng_state = character()))
  expected <- original_signature(context)
  for (R in c(1L, 6L)) {
    scope <- new.env(parent = globalenv())
    scope$run_trial_batch <- run_trial_batch
    environment(scope$run_trial_batch) <- scope
    calls <- 0L; dispatched <- 0L; observed <- character()
    scope$.simulation_signature <- function(payload) {
      if (identical(payload, context)) calls <<- calls + 1L
      original_signature(payload)
    }
    # Only this private unit scope replaces a validator; no public bypass exists.
    scope$.batch4_validate <- function(batch) {
      stopifnot(isTRUE(batch$unit_test), isTRUE(batch$test_only),
        all(startsWith(batch$tasks$profile_id, "unit_test")))
      invisible(TRUE)
    }
    tasks <- data.frame(task_id = paste0("unit_cache_", seq_len(R)),
      phase = "calibration_handoff_debug", scenario_id = "H0",
      profile_id = "unit_test_context_cache", replicate_id = seq_len(R),
      B = 2L, B_boot = 2L, master_seed = 1L, rule_id = "unit_rule")
    batch <- list(unit_test = TRUE, test_only = TRUE, phase = "calibration_handoff_debug",
      tasks = tasks, profiles = data.frame(profile_id = "unit_test_context_cache"),
      production_context = context, master_seed = 1L, target_rule = list(),
      design_spec = list(), scenarios = list(H0 = list()),
      streams = list(H0 = setNames(rep(list(list(synthetic_state = 1L)), R), as.character(seq_len(R)))),
      representative_tasks = character(), rng_schedule = data.frame(rng_state = character()),
      calibration_status = "not_calibrated", validation_status = "not_performed",
      batch_signature = "unit_context_cache_not_a_formal_plan")
    fake <- function(target_rule, design_spec, scenario_spec, run_spec,
                     failure_dir, component_streams, stage2_reservoir) {
      dispatched <<- dispatched + 1L
      observed <<- c(observed, run_spec$production_execution_context$execution_context_signature)
      list(run_status = "completed", record = list(phi_pos = 0L),
        streams = component_streams, audit = list(events = list()), timings = numeric())
    }
    folder <- file.path(root, paste0("private_R", R))
    scope$run_trial_batch(batch, folder, test_runner = fake)
    check(calls == 1L && dispatched == R, paste("one context hash for private fixture count", R))
    check(identical(observed, rep(expected, R)), "every context value equals the original uncached signature")
    calls <- 0L
    scope$run_trial_batch(batch, folder, resume = TRUE, test_runner = fake)
    check(calls == 1L && dispatched == R, "completed resume hashes once and dispatches no fixture again")
  }

  for (R in c(1L, 6L)) {
    ids <- c("candidate_a", "candidate_b")
    contexts <- setNames(lapply(ids, function(id) list(id = id, synthetic_bank = 1:3)), ids)
    tasks <- do.call(rbind, lapply(ids, function(id) do.call(rbind, lapply(c("H0", "H1"), function(s) {
      data.frame(task_id = paste(id, s, seq_len(R), sep = "__"), candidate_id = id,
        rule_id = id, scenario_id = s, replicate_id = seq_len(R),
        phase = "calibration_handoff_debug", profile_id = "synthetic_contract_only",
        search_signature = "synthetic_search", B = 2L, B_boot = 2L)
    }))))
    rownames(tasks) <- NULL
    search <- list(preparation = list(shortlist_ids = ids,
      config = list(n_S = 70L, r_L = 20L, r_U = 50L),
      candidates = setNames(lapply(ids, function(id) list(target_rule = list(mapping = data.frame()))), ids)),
      batches = setNames(lapply(ids, function(id) list(tasks = tasks[tasks$candidate_id == id, ],
        production_context = contexts[[id]])), ids), budget = list(R = R),
      calibration_id = "synthetic_contract_only", unit_test = FALSE)
    records <- tasks
    records$status <- "completed"; records$x <- 20L; records$M <- NA_integer_
    records$n_s <- records$n_new <- 70L; records$n_e <- records$n_cc <- 0L
    records$stage2_started <- FALSE; records$phi2 <- NA_integer_
    records$phi_pos <- records$stage1_positive <- records$stage2_positive <- 0L
    records$execution_origin <- "production_runtime_fresh_trial"
    records$calibration_id <- search$calibration_id; records$test_mode <- FALSE
    records$kernel_run_type <- "single_complete_trial_debug"
    records$kernel_record_signature <- "synthetic_contract_only_not_evidence"
    records$execution_context_signature <- vapply(records$candidate_id,
      function(id) original_signature(contexts[[id]]), character(1))
    scope <- new.env(parent = globalenv())
    scope$validate <- .validate_handoff_records; environment(scope$validate) <- scope
    calls <- 0L
    scope$.simulation_signature <- function(payload) {
      calls <<- calls + 1L
      original_signature(payload)
    }
    check(isTRUE(scope$validate(search, records)) && calls == 2L,
      paste("handoff hashes once per candidate for", nrow(records), "constructed records"))
    altered <- records; altered$execution_context_signature[1L] <- "changed"
    error <- tryCatch(scope$validate(search, altered), error = identity)
    check(inherits(error, "error"), "cached verification still rejects an altered record signature")
  }
  check(identical(caller_rng, .Random.seed), "signature tests preserve caller RNG")
  cat("Context signature cache checks passed:", checks,
    "; private constructed fixtures only, zero patients/trials/bootstrap/formal executions.\n")
})
