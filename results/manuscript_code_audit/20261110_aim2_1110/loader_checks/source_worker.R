.source_responsibility_worker <-
function (root, profile, output) 
{
    root <- normalizePath(root, winslash = "/", mustWork = TRUE)
    if (profile %in% c("user_aim1", "user_aim2", "user_calibration", 
        "user_validation")) 
        setwd(tempdir())
    else setwd(root)
    previous <- getwd()
    existed <- exists(".Random.seed", .GlobalEnv, inherits = FALSE)
    seed <- if (existed) 
        get(".Random.seed", .GlobalEnv, inherits = FALSE)
    else NULL
    kind <- RNGkind()
    namespaces <- loadedNamespaces()
    loaded <- character()
    forbid <- quote(stop("Source import attempted random generation/allocation.", 
        call. = FALSE))
    for (name in c("rnorm", "runif", "rbinom", "rchisq", "rgamma", 
        "rbeta", "rpois", "rexp", "rt", "rlnorm", "rmultinom")) {
        suppressMessages(trace(name, tracer = forbid, print = FALSE, 
            where = asNamespace("stats")))
    }
    for (name in c("sample", "sample.int", "set.seed")) {
        suppressMessages(trace(name, tracer = forbid, print = FALSE, 
            where = baseenv()))
    }
    guard_functions <- c("generate_prototype_data", ".prototype_draw_baselines", 
        "generate_stage1_cohort", "generate_stage2_baselines", 
        "draw_prototype_outcomes", "aim1_make_outcome_bank", 
        "simulate_complete_trial", "simulate_production_trial", 
        "run_aim1_replicate", "run_fixed_input_replicate", "bootstrap_prototype_ate", 
        "prepare_calibration_candidates", "run_hybrid_calibration", 
        "run_independent_validation")
    arm_guards <- function() {
        for (name in guard_functions) {
            if (exists(name, .GlobalEnv, inherits = FALSE)) {
                fn <- get(name, .GlobalEnv, inherits = FALSE)
                if (is.function(fn) && !inherits(fn, "functionWithTrace")) {
                  suppressMessages(trace(name, tracer = quote(stop("Source import invoked a data/trial/bootstrap/search function.", 
                    call. = FALSE)), print = FALSE, where = .GlobalEnv))
                }
            }
        }
    }
    remember <- function(file) {
        if (is.character(file) && length(file) == 1L) {
            file <- normalizePath(file, winslash = "/", mustWork = TRUE)
            prefix <- paste0(root, "/")
            loaded <<- c(loaded, if (startsWith(file, prefix)) substring(file, 
                nchar(prefix) + 1L) else file)
        }
    }
    assign("source", function(file, ...) {
        remember(file)
        value <- base::source(file, ...)
        arm_guards()
        value
    }, envir = .GlobalEnv)
    assign("sys.source", function(file, envir = baseenv(), ...) {
        remember(file)
        value <- base::sys.source(file, envir = envir, ...)
        arm_guards()
        value
    }, envir = .GlobalEnv)
    entry <- switch(profile, design = "R/load_design.R", simulation = "R/load_trial_runtime.R", 
        aim1 = "R/load_aim1.R", calibration = "R/load_calibration.R", 
        validation = "R/load_validation.R", user_aim1 = "user/simulation_aim1.R", 
        user_aim2 = "user/simulation_aim2.R", user_calibration = "user/aim2_calibration.R", 
        user_validation = "user/aim2_validation.R", stop("Unknown worker profile."))
    error <- tryCatch({
        get("source", .GlobalEnv)(file.path(root, entry), local = FALSE)
        NULL
    }, error = identity)
    legacy_batch <- NULL
    legacy_path <- file.path(root, "results/small_trial_verification/20261028_run01/random_trials/batch_spec.rds")
    if (profile == "simulation" && is.null(error) && file.exists(legacy_path)) {
        legacy_md5 <- unname(tools::md5sum(legacy_path))
        old_batch <- readRDS(legacy_path)
        original_fingerprints <- old_batch$source_fingerprints
        rejection <- tryCatch({
            .batch4_validate(old_batch)
            NULL
        }, error = identity)
        legacy_batch <- list(path = legacy_path, rejected = inherits(rejection, 
            "error"), message = if (inherits(rejection, "error")) conditionMessage(rejection) else NULL, 
            source_drift_rejection = inherits(rejection, "error") && 
                grepl("Batch source files changed|Supply existing unique source files", 
                  conditionMessage(rejection)), bytes_unchanged = identical(legacy_md5, 
                unname(tools::md5sum(legacy_path))), fingerprints_unchanged = identical(original_fingerprints, 
                readRDS(legacy_path)$source_fingerprints))
    }
    report <- list(profile = profile, success = is.null(error), 
        message = if (is.null(error)) NULL else conditionMessage(error), 
        loaded = unique(loaded), functions = ls(.GlobalEnv, all.names = TRUE), 
        legacy_batch = legacy_batch, cwd_unchanged = identical(getwd(), 
            previous), rng_unchanged = identical(existed, exists(".Random.seed", 
            .GlobalEnv, inherits = FALSE)) && identical(seed, 
            if (exists(".Random.seed", .GlobalEnv, inherits = FALSE)) get(".Random.seed", 
                .GlobalEnv, inherits = FALSE) else NULL) && identical(kind, 
            RNGkind()), tsahec_not_loaded = !"tsahec" %in% loadedNamespaces(), 
        imported_namespaces = setdiff(loadedNamespaces(), namespaces))
    saveRDS(report, output, version = 3L)
    if (!report$success || !report$cwd_unchanged || !report$rng_unchanged) {
        if (!is.null(report$message)) 
            message(report$message)
        quit(save = "no", status = 1L)
    }
}

args <- commandArgs(TRUE)
.source_responsibility_worker(args[1L], args[2L], args[3L])
