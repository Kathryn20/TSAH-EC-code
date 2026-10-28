# Directory-migration contracts only: no patient generation, trial, prediction,
# bootstrap, candidate search or formal preflight is executed by these checks.

.layout_loader_worker <- function(loader, output) {
  Sys.setenv(R_PARALLEL_PORT = "11000")
  seed_existed <- exists(".Random.seed", .GlobalEnv, inherits = FALSE)
  seed_before <- if (seed_existed) get(".Random.seed", .GlobalEnv) else NULL
  kind_before <- RNGkind()
  loaded <- character()
  for (name in c("rnorm", "runif", "rbinom", "rchisq", "rgamma", "rbeta",
                 "rpois", "rexp", "rt")) {
    suppressMessages(trace(name, tracer = quote(stop("A loader attempted an RNG draw.")),
      print = FALSE, where = asNamespace("stats")))
  }
  for (name in c("sample", "sample.int", "set.seed")) {
    suppressMessages(trace(name, tracer = quote(stop("A loader attempted RNG allocation.")),
      print = FALSE, where = baseenv()))
  }
  source <- function(file, ...) {
    loaded <<- c(loaded, as.character(file))
    base::source(file, ...)
  }
  assign("source", source, envir = .GlobalEnv)
  error <- tryCatch({ source(loader, local = FALSE); NULL }, error = identity)
  report <- list(loader = loader, success = is.null(error),
    message = if (is.null(error)) NULL else conditionMessage(error),
    loaded = unique(loaded), functions = ls(.GlobalEnv, all.names = TRUE),
    rng_unchanged = identical(seed_existed,
      exists(".Random.seed", .GlobalEnv, inherits = FALSE)) &&
      identical(seed_before, if (exists(".Random.seed", .GlobalEnv, inherits = FALSE))
        get(".Random.seed", .GlobalEnv) else NULL) && identical(kind_before, RNGkind()))
  saveRDS(report, output, version = 3L)
  if (!report$success || !report$rng_unchanged) quit(save = "no", status = 1L)
}

run_code_layout_tests <- function(audit_dir =
    "results/code_layout_migration/20261028_layout01/structural_checks") {
  checks <- 0L
  check <- function(value, label) {
    checks <<- checks + 1L
    if (!isTRUE(value)) stop("Code-layout check failed: ", label, call. = FALSE)
  }
  fails <- function(expr) inherits(tryCatch({ force(expr); NULL }, error = identity), "error")
  check(!dir.exists(audit_dir), "new audit directory, no existing output overwritten")
  dir.create(audit_dir, recursive = TRUE)
  before_seed <- if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL
  before_kind <- RNGkind()
  if (dir.exists(".prototype-lib")) .libPaths(unique(c(normalizePath(".prototype-lib"), .libPaths())))
  base::source("R/source_manifest.R", local = FALSE)
  root <- "results/code_layout_migration/20261028_layout01"
  snapshot <- file.path(root, "source_before")
  mapping <- unlist(jsonlite::read_json(file.path(root, "path_mapping.json")), use.names = TRUE)
  inventory <- .tsah_source_inventory()
  actual <- sort(c(list.files("R", "\\.R$", full.names = TRUE, recursive = TRUE),
                   list.files("development", "\\.R$", full.names = TRUE, recursive = TRUE)))
  check(!anyDuplicated(names(inventory)) && !anyDuplicated(unname(inventory)), "unique inventory identities")
  check(identical(sort(unname(inventory)), actual), "manifest includes every live main/development R file")
  check(all(file.exists(tsah_source_files("all"))), "all declared sources exist")
  check("R/source_manifest.R" %in% tsah_source_files("all"), "manifest fingerprints itself")
  for (scope in c("design", "simulation", "calibration", "validation", "production")) {
    paths <- tsah_source_files(scope)
    check(!anyDuplicated(paths) && all(file.exists(paths)), paste(scope, "complete unique existing paths"))
    check(all(startsWith(paths, "R/")), paste(scope, "excludes development provenance"))
    check("R/source_manifest.R" %in% paths, paste(scope, "includes manifest"))
  }
  check(fails(tsah_source_path("not_an_engine.R")), "unknown source identities rejected")
  check(fails(tsah_source_files("debug_override")), "unknown workflow scope rejected")
  loaders <- sort(list.files("R", "^load_.*\\.R$", full.names = TRUE))
  old_loaders <- sort(list.files(file.path(snapshot, "R"), "^load_.*\\.R$", full.names = TRUE))
  check(length(loaders) == 14L && length(old_loaders) == 13L, "13 preserved plus one clean runtime loader")
  check(all(file.path("R", basename(old_loaders)) %in% loaders), "all old loader entry paths retained")
  worker <- file.path(audit_dir, "loader_worker.R")
  dump(".layout_loader_worker", file = worker, envir = environment())
  cat("\nargs <- commandArgs(TRUE)\n.layout_loader_worker(args[1L], args[2L])\n", file = worker, append = TRUE)
  reports <- list()
  clean_scopes <- c("load_design.R" = "design", "load_trial_runtime.R" = "simulation",
                    "load_calibration.R" = "calibration", "load_validation.R" = "validation")
  dev_functions <- c("build_complete_trial_debug_inputs", "prepare_batch4_pilots", "prepare_validation_debug",
    "run_validation_debug", "prepare_hybrid_calibration_debug", "run_hybrid_calibration_debug",
    "prepare_precision_pilot", "prepare_prediction_pilot", "prepare_true_x_pilot", "prepare_precision11_pilot")
  for (loader in loaders) {
    id <- basename(loader)
    output <- file.path(audit_dir, paste0(id, ".rds"))
    log <- file.path(audit_dir, paste0(id, ".log"))
    status <- suppressWarnings(system2("/opt/homebrew/bin/Rscript", c("--vanilla", shQuote(worker),
      shQuote(loader), shQuote(output)), stdout = log, stderr = log))
    check(identical(status, 0L) && file.exists(output), paste(id, "fresh process import"))
    report <- readRDS(output); reports[[id]] <- report
    check(report$success && report$rng_unchanged, paste(id, "definitions only with RNG blocked"))
    check(all(report$loaded %in% tsah_source_files("all")), paste(id, "all loaded files in explicit inventory"))
    if (id %in% names(clean_scopes)) {
      scope <- clean_scopes[[id]]
      check(all(report$loaded %in% tsah_source_files(scope)), paste(id, "loaded dependencies fully fingerprinted"))
      check(!any(startsWith(report$loaded, "development/")), paste(id, "no development source loaded"))
      check(!any(dev_functions %in% report$functions), paste(id, "no development controller functions"))
    }
    if (id == "load_design.R") {
      check(!any(c("generate_stage1_data", "simulate_complete_trial", "make_stage2_reservoir") %in% report$functions),
        "design loader excludes simulation/DGP")
    }
    if (id == "load_validation.R") {
      check(!any(c("prepare_calibration_candidates", "run_hybrid_calibration", "prepare_hybrid_calibration") %in% report$functions),
        "formal validation excludes candidate-generation/search controller")
    }
  }
  script_mapping <- mapping[startsWith(names(mapping), "scripts/")]
  check(length(script_mapping) == 15L, "all 15 historical script entry points represented")
  for (old in names(script_mapping)) {
    expr <- parse(old, keep.source = FALSE)
    check(length(expr) == 1L && identical(expr[[1L]][[1L]], as.name("source")) &&
      identical(expr[[1L]][[2L]], script_mapping[[old]]) && file.exists(script_mapping[[old]]),
      paste("script compatibility wrapper", old))
  }
  # Compare original and relocated function ASTs after ONLY path/provenance
  # normalization. No statistical expression or RNG statement is normalized.
  definitions <- function(paths) {
    result <- list()
    for (path in paths) for (expr in parse(path, keep.source = FALSE)) {
      if (is.call(expr) && identical(expr[[1L]], as.name("<-")) &&
          is.symbol(expr[[2L]]) && is.call(expr[[3L]]) && identical(expr[[3L]][[1L]], as.name("function"))) {
        name <- as.character(expr[[2L]])
        if (!is.null(result[[name]])) stop("Duplicate top-level function identity: ", name)
        result[[name]] <- list(expr = expr[[3L]], path = path)
      }
    }
    result
  }
  old_r <- list.files(file.path(snapshot, "R"), "\\.R$", full.names = TRUE)
  old_defs <- definitions(old_r)
  new_defs <- definitions(actual[!grepl("/load_[^/]+$", actual)])
  normalize <- function(x) {
    if (is.character(x)) {
      for (old in names(mapping)) x <- gsub(old, mapping[[old]], x, fixed = TRUE)
      return(x)
    }
    if (is.call(x)) {
      if (identical(x[[1L]], as.name("tsah_source_files"))) return(as.name(".DIRECTORY_SOURCE_MANIFEST"))
      if (identical(x[[1L]], as.name("list.files")) && length(x) >= 2L && identical(x[[2L]], "R")) {
        return(as.name(".DIRECTORY_SOURCE_MANIFEST"))
      }
      return(as.call(lapply(as.list(x), normalize)))
    }
    if (is.pairlist(x)) return(as.pairlist(lapply(x, normalize)))
    if (is.expression(x)) return(as.expression(lapply(x, normalize)))
    x
  }
  helper_changes <- c(".validation_engine_source_paths", ".validation_orchestration_source_paths",
    ".production_critical_source_paths", ".preflight12_resource_static_engine")
  ast <- list()
  for (name in names(old_defs)) {
    check(!is.null(new_defs[[name]]), paste("retained function", name))
    equal <- identical(normalize(old_defs[[name]]$expr), normalize(new_defs[[name]]$expr))
    if (!name %in% helper_changes) check(equal, paste("unchanged computation AST", name))
    ast[[name]] <- list(old_path = sub(paste0(snapshot, "/"), "", old_defs[[name]]$path, fixed = TRUE),
      new_path = new_defs[[name]]$path, equal_after_path_provenance_normalization = equal,
      documented_source_helper_change = name %in% helper_changes)
  }
  check(identical(old_defs$summarize_pilot_runtime$expr, new_defs$summarize_pilot_runtime$expr),
    "extracted runtime summarizer identical AST without normalization")
  # Old task sources must remain stale rather than being silently translated.
  base::source("R/load_calibration.R", local = FALSE)
  check(all(normalizePath(unique(c(reports$load_calibration.R$loaded, reports$load_validation.R$loaded)),
      mustWork = TRUE) %in% normalizePath(.production_critical_source_paths(), mustWork = TRUE)),
    "production critical paths cover actual calibration/validation dependencies")
  old_batch_path <- "results/small_trial_verification/20261028_run01/random_trials/batch_spec.rds"
  check(file.exists(old_batch_path), "preserved historical batch available")
  old_hash <- unname(tools::md5sum(old_batch_path))
  old_batch <- readRDS(old_batch_path)
  check(fails(.batch4_validate(old_batch)), "historical plan refuses source drift before execution")
  check(identical(old_hash, unname(tools::md5sum(old_batch_path))), "historical plan not re-stamped")
  check(fails(.simulation_replay_source_check(list(execution_source_fingerprints = old_batch$source_fingerprints))),
    "historical execution-source replay refuses drift")
  check(identical(before_seed, if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", .GlobalEnv) else NULL) &&
    identical(before_kind, RNGkind()), "entire structural suite leaves RNG unchanged")
  summary <- list(status = "passed", checks = checks, loaders = length(loaders),
    functions_compared = length(old_defs), parse_files = length(actual), wrapper_scripts = length(script_mapping),
    source_helper_changes = helper_changes, new_patient_generations = 0L, trial_executions = 0L,
    bootstrap_executions = 0L, formal_calibration_executions = 0L, formal_validation_executions = 0L)
  jsonlite::write_json(summary, file.path(audit_dir, "summary.json"), pretty = TRUE, auto_unbox = TRUE, null = "null")
  jsonlite::write_json(ast, file.path(audit_dir, "function_ast_comparison.json"), pretty = TRUE, auto_unbox = TRUE)
  jsonlite::write_json(reports, file.path(audit_dir, "loader_reports.json"), pretty = TRUE, auto_unbox = TRUE, null = "null")
  summary
}
