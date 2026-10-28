# D2: reuse Section 4.1 planning probabilities and the existing mapping builder.
# Frozen objects here are computationally sealed PLANNING mappings. They do not
# certify calibration, independent validation, admissibility or clinical use.

# Purpose: canonicalize only the inputs that determine a target-size mapping.
# Input: a planning-config list with explicit Stage 1 bounds, priors, thresholds,
# grid and optional M_cap. Output: normalized planning config, without expansion.
# Manuscript: template.tex (df9e585), Sections 4.1/4.2, lines 473-552;
# working grids/no expansion: Section 7.3, lines 1071-1079.
.target_planning_config <- function(config) {
  required <- c("n_S", "r_L", "r_U", "experimental_prior", "control_prior",
                "eta", "theta_L", "theta_U", "candidates")
  if (!is.list(config) || is.null(names(config)) || anyDuplicated(names(config)) ||
      !all(required %in% names(config))) {
    stop("Supply every explicit target-planning configuration field.", call. = FALSE)
  }
  validate_stage1_rule(config$n_S, config$r_L, config$r_U)
  if (config$r_U - config$r_L < 2L) {
    stop("A target mapping requires at least one continuation count.", call. = FALSE)
  }
  prior <- function(value, name) {
    if (!is.numeric(value) || is.complex(value) || length(value) != 2L ||
        any(!is.finite(value)) || any(value <= 0)) {
      stop(name, " must contain two finite positive beta shapes.", call. = FALSE)
    }
    as.numeric(value)
  }
  probability <- function(value, name) {
    if (!is.numeric(value) || is.complex(value) || length(value) != 1L ||
        !is.finite(value) || value < 0 || value > 1) {
      stop(name, " must be one finite probability in [0,1].", call. = FALSE)
    }
    as.numeric(value)
  }
  eta <- probability(config$eta, "eta")
  theta_L <- probability(config$theta_L, "theta_L")
  theta_U <- probability(config$theta_U, "theta_U")
  if (theta_L >= theta_U) stop("Require theta_L < theta_U.", call. = FALSE)
  grid <- config$candidates
  if (!is.numeric(grid) || is.complex(grid) || !length(grid) ||
      any(!is.finite(grid)) || any(grid < 1 | grid != floor(grid)) ||
      any(grid > .Machine$integer.max)) {
    stop("candidates must be finite positive integers.", call. = FALSE)
  }
  grid <- sort(unique(as.integer(grid)))
  cap <- config[["M_cap"]]
  if (!is.null(cap) && (!is.numeric(cap) || is.complex(cap) || length(cap) != 1L ||
      !is.finite(cap) || cap != max(grid))) {
    stop("This design interface permits no grid expansion: M_cap must equal max(candidates).",
         call. = FALSE)
  }
  list(n_S = as.integer(config$n_S), r_L = as.integer(config$r_L),
       r_U = as.integer(config$r_U),
       experimental_prior = prior(config$experimental_prior, "experimental_prior"),
       control_prior = prior(config$control_prior, "control_prior"), eta = eta,
       theta_L = theta_L, theta_U = theta_U, candidates = grid,
       M_cap = as.integer(max(grid)))
}

# Purpose: construct one candidate mapping using existing PoP/PreP/minimum-M code.
# Input: one explicit threshold pair and planning parameters; no search defaults.
# Output: existing tsah_target_map with every continuation count and M=0 path.
# Manuscript: template.tex (df9e585), Sections 4.1/4.2, lines 473-552.
build_design_target_map <- function(n_S, r_L, r_U, experimental_prior,
                                    control_prior, eta, theta_L, theta_U,
                                    candidates) {
  config <- .target_planning_config(list(n_S = n_S, r_L = r_L, r_U = r_U,
    experimental_prior = experimental_prior, control_prior = control_prior,
    eta = eta, theta_L = theta_L, theta_U = theta_U, candidates = candidates))
  do.call(build_target_map, config)
}

# Purpose: inspect stored search traces for internal rule/config consistency.
# Input: an existing tsah_target_map; output: canonical config/map/path payload.
# This does not independently recompute every PoP/PreP or establish calibration.
# Manuscript: template.tex (df9e585), Section 4.2, lines 541-552, 563, 587.
.validate_target_map_payload <- function(target_map) {
  if (!inherits(target_map, "tsah_target_map") || !is.list(target_map) ||
      !all(c("mapping", "path_results", "config", "calibration_status") %in% names(target_map)) ||
      !identical(target_map$calibration_status, "not_evaluated")) {
    stop("Supply an uncalibrated tsah_target_map from the planning builder.", call. = FALSE)
  }
  config <- .target_planning_config(target_map$config)
  continuation <- seq.int(config$r_L + 1L, config$r_U - 1L)
  mapping <- target_map$mapping
  wanted <- c("x", "M", "status", "max_PreP")
  if (!is.data.frame(mapping) || !identical(names(mapping), wanted) ||
      nrow(mapping) != length(continuation) ||
      !is.numeric(mapping$x) || is.complex(mapping$x) || any(!is.finite(mapping$x)) ||
      !identical(as.numeric(mapping$x), as.numeric(continuation)) ||
      !is.numeric(mapping$M) || is.complex(mapping$M) || any(!is.finite(mapping$M)) ||
      any(mapping$M != floor(mapping$M)) ||
      any(!mapping$M %in% c(0L, config$candidates)) ||
      !is.character(mapping$status) || anyNA(mapping$status) ||
      !is.numeric(mapping$max_PreP) || is.complex(mapping$max_PreP) ||
      any(!is.finite(mapping$max_PreP)) || any(mapping$max_PreP < 0 | mapping$max_PreP > 1)) {
    stop("Mapping must retain exactly all ordered continuation paths and valid M/status/PreP fields.",
         call. = FALSE)
  }
  paths <- target_map$path_results
  if (!is.list(paths) || length(paths) != length(continuation)) {
    stop("Every continuation path needs its complete target-size search trace.", call. = FALSE)
  }
  normalized <- vector("list", length(paths))
  for (i in seq_along(paths)) {
    path <- paths[[i]]
    if (!is.list(path) || !all(c("M", "status", "grid", "config", "calibration_status") %in% names(path)) ||
        !identical(path$calibration_status, "not_evaluated")) {
      stop("Each path must be an uncalibrated target-selection result.", call. = FALSE)
    }
    pc <- path$config
    # Legacy select_target_size() stores x/n_S but not the gate boundaries;
    # those are declared once by build_target_map() at the mapping level.
    pc_complete <- pc
    for (bound in c("r_L", "r_U")) {
      if (is.null(pc_complete[[bound]])) pc_complete[[bound]] <- config[[bound]]
    }
    path_config <- .target_planning_config(pc_complete)
    if (!identical(path_config, config) || !is.numeric(pc$x) || is.complex(pc$x) || length(pc$x) != 1L ||
        !is.finite(pc$x) || pc$x != continuation[i] ||
        !is.logical(pc$expansion) || length(pc$expansion) != 1L ||
        is.na(pc$expansion) || pc$expansion ||
        !is.numeric(pc$searched_candidates) || is.complex(pc$searched_candidates) ||
        !identical(as.numeric(pc$searched_candidates), as.numeric(config$candidates))) {
      stop("Path configuration does not match the complete mapping or expands its grid.", call. = FALSE)
    }
    grid <- path$grid
    if (!is.data.frame(grid) || !identical(names(grid), c("m", "PreP")) ||
        nrow(grid) != length(config$candidates) || !is.numeric(grid$m) || is.complex(grid$m) ||
        !identical(as.numeric(grid$m), as.numeric(config$candidates)) ||
        !is.numeric(grid$PreP) || is.complex(grid$PreP) ||
        any(!is.finite(grid$PreP)) || any(grid$PreP < 0 | grid$PreP > 1)) {
      stop("Path trace must contain finite PreP for exactly the declared candidate grid.", call. = FALSE)
    }
    qualifying <- grid$m[grid$PreP >= config$theta_U]
    chosen <- if (length(qualifying)) min(qualifying) else 0L
    status <- if (length(qualifying)) "selected" else if (max(grid$PreP) < config$theta_L) {
      "post_continuation_futility"
    } else "target_size_infeasible_within_grid"
    if (!is.numeric(path$M) || is.complex(path$M) || length(path$M) != 1L || !is.finite(path$M) ||
        path$M != chosen || !identical(path$status, status) ||
        mapping$M[i] != chosen || mapping$status[i] != status ||
        abs(mapping$max_PreP[i] - max(grid$PreP)) > 1e-12) {
      stop("Stored M/status does not satisfy the declared minimum-PreP rule.", call. = FALSE)
    }
    normalized[[i]] <- list(x = as.integer(continuation[i]), M = as.integer(chosen),
      status = status, grid = data.frame(m = config$candidates, PreP = as.numeric(grid$PreP)))
  }
  list(config = config,
       mapping = data.frame(x = as.integer(mapping$x), M = as.integer(mapping$M),
         status = mapping$status, max_PreP = as.numeric(mapping$max_PreP),
         stringsAsFactors = FALSE), path_results = normalized)
}

# Purpose: fingerprint a deterministic R-serialized payload without dependencies.
# Input: an ordinary list; output: a 32-hex MD5 integrity checksum.
# This is accidental-change detection, not an authentication/security signature.
# Manuscript traceability: Section 4.2 freezing, template.tex (df9e585), line 587.
.target_rule_md5 <- function(payload) {
  path <- tempfile("target-rule-integrity-", fileext = ".bin")
  on.exit(unlink(path), add = TRUE)
  writeBin(serialize(payload, NULL, version = 3L), path)
  hash <- unname(tools::md5sum(path))
  if (length(hash) != 1L || is.na(hash)) stop("Cannot fingerprint target rule.", call. = FALSE)
  hash
}

# Purpose: validate an explicit manuscript-version binding.
# Input: one full Git commit SHA; output: normalized lowercase SHA.
# Manuscript traceability: fixed rule provenance, Section 4.2, line 587.
.target_rule_commit <- function(value) {
  if (!is.character(value) || length(value) != 1L || is.na(value) ||
      !grepl("^[[:xdigit:]]{40}$", value)) {
    stop("Supply the full 40-hex manuscript commit for this rule.", call. = FALSE)
  }
  tolower(value)
}

# Purpose: freeze one internally checked planning mapping and its full traces.
# Input: target-map builder output, explicit source commit and optional rule ID.
# Output: deterministic integrity-locked artifact, always not_calibrated.
# Manuscript: template.tex (df9e585), Section 4.2 line 587; this computational
# freeze is NOT the final calibrated/validated design-selection freeze.
freeze_target_map <- function(target_map, manuscript_commit, rule_id = NULL) {
  checked <- .validate_target_map_payload(target_map)
  commit <- .target_rule_commit(manuscript_commit)
  schema <- "tsah_frozen_planning_map_v1"
  if (is.null(rule_id)) {
    rule_id <- paste0("planning-map-", substr(.target_rule_md5(list(
      schema = schema, manuscript_commit = commit, config = checked$config,
      mapping = checked$mapping, path_results = checked$path_results)), 1L, 16L))
  }
  if (!is.character(rule_id) || length(rule_id) != 1L || is.na(rule_id) ||
      !nzchar(trimws(rule_id))) stop("rule_id must be one nonblank string.", call. = FALSE)
  payload <- list(schema_version = schema, rule_id = rule_id,
    manuscript_commit = commit, calibration_status = "not_calibrated",
    validation_status = "not_performed", admissible = NA,
    freeze_status = "computational_integrity_locked",
    config = checked$config, mapping = checked$mapping,
    path_results = checked$path_results,
    qualification = paste("Structural/search-trace and integrity checks only;",
      "no full hybrid calibration or independent validation is certified."))
  out <- c(payload, list(integrity = list(algorithm = "md5_R_serialize_v3",
                                        payload_md5 = .target_rule_md5(payload))))
  structure(out, class = "tsah_frozen_target_map")
}

# Purpose: check frozen contents and optional expected planning/source bindings.
# Input: frozen artifact; optional expected planning config and full source SHA.
# Output: invisible TRUE, or an ordinary mismatch/tamper/schema error.
# Manuscript: template.tex (df9e585), Section 4.2 line 587 and Section 7.3 line1079.
validate_frozen_target_map <- function(rule, expected_config = NULL,
                                       expected_manuscript_commit = NULL) {
  required <- c("schema_version", "rule_id", "manuscript_commit", "calibration_status",
    "validation_status", "admissible", "freeze_status", "config", "mapping",
    "path_results", "qualification", "integrity")
  if (!identical(class(rule), "tsah_frozen_target_map") || !is.list(rule) ||
      !identical(names(rule), required) ||
      !identical(rule$schema_version, "tsah_frozen_planning_map_v1") ||
      !identical(rule$calibration_status, "not_calibrated") ||
      !identical(rule$validation_status, "not_performed") ||
      !identical(rule$freeze_status, "computational_integrity_locked") ||
      !identical(rule$admissible, NA)) {
    stop("Unsupported or mislabelled frozen planning-map artifact.", call. = FALSE)
  }
  integrity <- rule$integrity
  if (!is.list(integrity) || !identical(names(integrity), c("algorithm", "payload_md5")) ||
      !identical(integrity$algorithm, "md5_R_serialize_v3") ||
      !is.character(integrity$payload_md5) || length(integrity$payload_md5) != 1L ||
      is.na(integrity$payload_md5)) {
    stop("Frozen target rule has no supported integrity checksum.", call. = FALSE)
  }
  payload <- unclass(rule)[setdiff(names(rule), "integrity")]
  if (!identical(.target_rule_md5(payload), integrity$payload_md5)) {
    stop("Frozen target rule integrity check failed: contents were changed.", call. = FALSE)
  }
  .target_rule_commit(rule$manuscript_commit)
  cfg <- .target_planning_config(rule$config)
  if (!identical(cfg, rule$config) || !is.data.frame(rule$mapping) ||
      !identical(rule$mapping$x, seq.int(cfg$r_L + 1L, cfg$r_U - 1L)) ||
      length(rule$path_results) != nrow(rule$mapping)) {
    stop("Frozen target rule no longer contains its complete canonical mapping.", call. = FALSE)
  }
  if (!is.character(rule$rule_id) || length(rule$rule_id) != 1L ||
      is.na(rule$rule_id) || !nzchar(trimws(rule$rule_id))) {
    stop("Frozen target rule has an invalid rule identifier.", call. = FALSE)
  }
  # Validate trace coherence even for an externally restored artifact. This is
  # inexpensive structural checking, not another predictive-probability run.
  paths <- lapply(seq_along(rule$path_results), function(i) {
    path <- rule$path_results[[i]]
    if (!is.list(path) || !identical(names(path), c("x", "M", "status", "grid")) ||
        !identical(path$x, rule$mapping$x[i])) {
      stop("Frozen search trace does not match its continuation path.", call. = FALSE)
    }
    list(M = path$M, status = path$status, grid = path$grid,
      config = c(cfg, list(x = path$x, searched_candidates = cfg$candidates,
                           expansion = FALSE)), calibration_status = "not_evaluated")
  })
  rebuilt <- structure(list(config = cfg, mapping = rule$mapping,
    path_results = paths, calibration_status = "not_evaluated"), class = "tsah_target_map")
  checked <- .validate_target_map_payload(rebuilt)
  if (!identical(checked$mapping, rule$mapping) ||
      !identical(checked$path_results, rule$path_results)) {
    stop("Frozen target rule contains a noncanonical or inconsistent search trace.", call. = FALSE)
  }
  # The checksum protects every trace and field after the structural freeze.
  # Compare expected scientific fields canonically, allowing integer/double
  # count representations but no threshold/prior/grid/boundary substitutions.
  if (!is.null(expected_config) &&
      !identical(.target_planning_config(expected_config), cfg)) {
    stop("Expected planning configuration does not match the frozen target rule.", call. = FALSE)
  }
  if (!is.null(expected_manuscript_commit) &&
      !identical(.target_rule_commit(expected_manuscript_commit), rule$manuscript_commit)) {
    stop("Expected manuscript version does not match the frozen target rule.", call. = FALSE)
  }
  invisible(TRUE)
}

# Purpose: look up one continuation-path target under explicit runtime bindings.
# Input: frozen rule, x, expected planning config and expected full source SHA.
# Output: M/status/PreP/provenance; M=0 remains a no-Stage-2 continuation outcome.
# Manuscript: template.tex (df9e585), Sections 3/4.2, lines 453-455, 541-552, 587.
query_target_size <- function(rule, x, expected_config,
                               expected_manuscript_commit) {
  if (missing(expected_config) || missing(expected_manuscript_commit) ||
      is.null(expected_config) || is.null(expected_manuscript_commit)) {
    stop("Query requires explicit expected_config and expected_manuscript_commit.", call. = FALSE)
  }
  validate_frozen_target_map(rule, expected_config, expected_manuscript_commit)
  cfg <- rule$config
  gate <- stage1_gate(x, cfg$n_S, cfg$r_L, cfg$r_U)
  if (!gate$is_continuation) {
    stop("Query a target only after a Stage 1 continuation result.", call. = FALSE)
  }
  row <- match(as.integer(x), rule$mapping$x)
  if (is.na(row)) stop("Continuation path is missing from the frozen mapping.", call. = FALSE)
  selected <- rule$mapping[row, , drop = FALSE]
  trace <- rule$path_results[[row]]$grid
  at_M <- if (selected$M > 0L) trace$PreP[match(selected$M, trace$m)] else NA_real_
  list(x = as.integer(x), M = selected$M, status = selected$status,
       PreP_at_M = at_M, max_PreP = selected$max_PreP,
       stage2_should_start = selected$M > 0L, eta = cfg$eta,
       theta_U = cfg$theta_U, rule_id = rule$rule_id,
       manuscript_commit = rule$manuscript_commit,
       calibration_status = rule$calibration_status, admissible = NA,
       integrity_md5 = rule$integrity$payload_md5,
       qualification = "Planning lookup only; not a calibrated or validated final M.")
}
