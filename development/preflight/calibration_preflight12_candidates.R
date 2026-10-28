# Batch 12 deterministic preflight acceleration only. Source after the existing
# design/candidate loader. No DGP, trial, bootstrap or execution controller is
# loaded here; the original preparation payload remains a PLANNING artifact.

# Purpose: collision-free finite numeric argument keys without temporary files.
# Input: a named list of ordinary integer/double vectors. Output: an exact key,
# or NULL for unsupported attributes/types (which the legacy function handles).
# Hexadecimal double formatting preserves every represented floating-point bit
# relevant to these finite beta parameters; type/length delimit vector arguments.
.preflight12_numeric_key <- function(arguments) {
  if (!is.list(arguments) || is.null(names(arguments)) ||
      anyDuplicated(names(arguments))) return(NULL)
  pieces <- lapply(arguments, function(value) {
    if (!typeof(value) %in% c("integer", "double") ||
        !is.null(attributes(value)) || any(!is.finite(value))) return(NULL)
    encoded <- if (typeof(value) == "integer") as.character(value) else sprintf("%a", value)
    paste0(typeof(value), "[", length(value), "]:", paste(encoded, collapse = ","))
  })
  if (any(vapply(pieces, is.null, logical(1)))) return(NULL)
  paste(paste0(names(arguments), "=", unlist(pieces, use.names = FALSE)), collapse = ";")
}

# Purpose: locally memoize exactly repeated legacy probability calls.
# Input: canonical search config and optional progress callback. Output: local
# wrappers/cache audit. All arguments determine each cache key; no approximation,
# rounded key, posterior recurrence, changed tolerance or new formula is used.
.preflight12_probability_cache <- function(config, progress = NULL) {
  if (!is.null(progress) && !is.function(progress)) {
    stop("progress must be NULL or a function accepting one event list.", call. = FALSE)
  }
  original_pop <- posterior_superiority
  original_mass <- beta_binomial_mass
  pop_cache <- new.env(hash = TRUE, parent = emptyenv())
  mass_cache <- new.env(hash = TRUE, parent = emptyenv())
  counts <- new.env(parent = emptyenv())
  for (name in c("pop_calls", "pop_hits", "pop_computed", "pop_uncached",
                 "mass_calls", "mass_hits", "mass_computed", "mass_uncached")) counts[[name]] <- 0L

  # Each vector identity denotes these FULL vectors, validated with identical()
  # on every lookup. Computing their long exact key once avoids serializing
  # hundreds of identical vector elements on every repeated posterior call.
  vector_shapes <- lapply(config$candidates, function(m) {
    t <- 0:m
    list(a_C = config$control_prior[1L] + t,
         b_C = config$control_prior[2L] + m - t)
  })
  names(vector_shapes) <- as.character(config$candidates)
  vector_keys <- vapply(vector_shapes, .preflight12_numeric_key, character(1))
  vector_ids <- setNames(seq_along(vector_shapes), names(vector_shapes))
  emit <- function(event) if (!is.null(progress)) progress(event)

  pop <- function(a_E, b_E, a_C, b_C) {
    counts$pop_calls <- counts$pop_calls + 1L
    args <- list(a_E = a_E, b_E = b_E, a_C = a_C, b_C = b_C)
    scalar_key <- .preflight12_numeric_key(args[1:2])
    family <- as.character(length(a_C) - 1L)
    expected <- vector_shapes[[family]]
    vector_match <- !is.null(expected) && identical(a_C, expected$a_C) &&
      identical(b_C, expected$b_C)
    key <- if (!is.null(scalar_key) && vector_match) {
      paste0(scalar_key, ";full_vector_identity=", vector_ids[[family]])
    } else .preflight12_numeric_key(args)
    if (is.null(key)) {
      counts$pop_uncached <- counts$pop_uncached + 1L
      return(do.call(original_pop, args))
    }
    if (exists(key, pop_cache, inherits = FALSE)) {
      counts$pop_hits <- counts$pop_hits + 1L
      return(get(key, pop_cache, inherits = FALSE))
    }
    value <- do.call(original_pop, args)
    assign(key, value, pop_cache)
    counts$pop_computed <- counts$pop_computed + 1L
    if (counts$pop_computed %% 100L == 0L) {
      emit(list(event = "posterior_computed", computed = counts$pop_computed,
                calls = counts$pop_calls, hits = counts$pop_hits))
    }
    value
  }
  mass <- function(m, a, b) {
    counts$mass_calls <- counts$mass_calls + 1L
    args <- list(m = m, a = a, b = b)
    key <- .preflight12_numeric_key(args)
    if (is.null(key)) {
      counts$mass_uncached <- counts$mass_uncached + 1L
      return(do.call(original_mass, args))
    }
    if (exists(key, mass_cache, inherits = FALSE)) {
      counts$mass_hits <- counts$mass_hits + 1L
      return(get(key, mass_cache, inherits = FALSE))
    }
    value <- do.call(original_mass, args)
    assign(key, value, mass_cache)
    counts$mass_computed <- counts$mass_computed + 1L
    value
  }
  snapshot <- function() {
    list(counts = as.list.environment(counts, all.names = TRUE),
      posterior_entries = length(ls(pop_cache, all.names = TRUE)),
      mass_entries = length(ls(mass_cache, all.names = TRUE)),
      cache_value_bytes = as.numeric(object.size(as.list.environment(pop_cache,
        all.names = TRUE))) + as.numeric(object.size(as.list.environment(mass_cache,
        all.names = TRUE))),
      full_vector_identity_dictionary = lapply(seq_along(vector_shapes), function(i) {
        list(identity = unname(vector_ids[i]), arguments = vector_shapes[[i]],
             exact_key = vector_keys[i])
      }),
      key_method = "Exact hexadecimal finite numeric arguments; full vector identities verified by identical on every lookup.")
  }
  list(posterior_superiority = pop, beta_binomial_mass = mass, snapshot = snapshot)
}

# Purpose: prepare the full declared grid faster, preserving all original
# probability formulas, builder bodies, traces, representative IDs and ranking.
# Input: existing explicit search config and optional one-event-list callback.
# Output: list(preparation=<unchanged existing payload>, memoization_audit=...).
# Manuscript: 3862145 Section 4.1/4.2 and Supplement S2; reference preparation
# only, never a hybrid-calibrated winner. This function consumes no RNG.
prepare_preflight12_candidates <- function(config, progress = NULL) {
  cfg <- .calibration_search_config(config)
  if (!is.null(progress) && !is.function(progress)) {
    stop("progress must be NULL or a function accepting one event list.", call. = FALSE)
  }
  legacy <- list(prepare_calibration_candidates = prepare_calibration_candidates,
    build_design_target_map = build_design_target_map,
    build_target_map = build_target_map, select_target_size = select_target_size,
    predictive_probability = predictive_probability,
    posterior_superiority = posterior_superiority,
    beta_binomial_mass = beta_binomial_mass)
  memo <- .preflight12_probability_cache(cfg, progress)
  scope <- new.env(parent = environment(prepare_calibration_candidates))
  scope$posterior_superiority <- memo$posterior_superiority
  scope$beta_binomial_mass <- memo$beta_binomial_mass
  scope$predictive_probability <- predictive_probability
  environment(scope$predictive_probability) <- scope
  # The old candidate builder creates its selector scope with this environment
  # as parent. Its own body and PreP cache remain entirely unchanged.
  scope$build_design_target_map <- build_design_target_map
  environment(scope$build_design_target_map) <- scope
  builder <- prepare_calibration_candidates
  environment(builder) <- scope
  if (!is.null(progress)) progress(list(event = "preparation_started",
    threshold_pairs = length(cfg$eta_grid) * length(cfg$theta_U_grid),
    continuation_paths = cfg$r_U - cfg$r_L - 1L,
    candidate_M_count = length(cfg$candidates)))
  start <- proc.time()[["elapsed"]]
  preparation <- builder(config)
  elapsed <- proc.time()[["elapsed"]] - start
  validate_calibration_preparation(preparation)
  audit <- c(list(schema = "tsah_preflight12_exact_memoization_v1",
    config = cfg, preparation_signature = preparation$preparation_signature,
    statistical_formula_changed = FALSE, global_function_replacement = FALSE,
    patients_generated = 0L, bootstrap_executions = 0L, trial_executions = 0L,
    elapsed_seconds = elapsed,
    legacy_body_signatures = lapply(legacy, function(fun) .target_rule_md5(body(fun))),
    cloned_bodies_identical = c(candidate_builder = identical(body(builder),
      body(legacy$prepare_calibration_candidates)),
      design_builder = identical(body(scope$build_design_target_map), body(legacy$build_design_target_map)),
      predictive_probability = identical(body(scope$predictive_probability), body(legacy$predictive_probability)))),
    memo$snapshot())
  if (!is.null(progress)) progress(list(event = "preparation_completed",
    posterior_computed = audit$counts$pop_computed,
    posterior_hits = audit$counts$pop_hits,
    threshold_pairs = preparation$threshold_pair_count,
    unique_mappings = preparation$unique_mapping_count,
    elapsed_seconds = elapsed))
  list(preparation = preparation, memoization_audit = audit)
}
