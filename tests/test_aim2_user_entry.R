# Definition/configuration/dispatch checks only: no package load, search or trials.
entry <- normalizePath(file.path("user", "simulation_aim2.R"), mustWork = TRUE)
entry_hash <- unname(tools::md5sum(entry))
legacy <- normalizePath(file.path("scripts", "package", "run_simulation_aim2.R"),
                        mustWork = TRUE)
legacy_hash <- unname(tools::md5sum(legacy))
helper <- normalizePath("R/simulation/aim2_user_runtime.R", mustWork = TRUE)
helper_hash <- unname(tools::md5sum(helper))
stopifnot(length(readLines(entry)) < 50L)
original_wd <- getwd()
set.seed(42)
original_rng <- .Random.seed
original_namespaces <- loadedNamespaces()
scope <- new.env(parent = globalenv())
scratch <- tempfile("aim2_entry_")
stopifnot(dir.create(scratch))
scratch <- normalizePath(scratch, winslash = "/", mustWork = TRUE)
setwd(scratch)
source(entry, local = scope)
sys_scope <- new.env(parent = globalenv())
sys.source(entry, envir = sys_scope)
stopifnot(identical(getwd(), scratch), identical(.Random.seed, original_rng),
          identical(sort(loadedNamespaces()), sort(original_namespaces)),
          identical(normalizePath(scope$.aim2_user$root), original_wd),
          identical(sys_scope$.aim2_user$root, scope$.aim2_user$root),
          is.function(sys_scope$prepare_aim2_user))

config <- scope$aim2_config("output", calibration_seed = 2026110601L)
stopifnot(identical(config$search$M_range, 140:200),
          identical(config$search$eta_grid, .93),
          identical(config$search$theta_U_grid, .45),
          identical(config$budget, list(R_calibration = 5L, R_validation = 0L,
                                       B = 100L, B_boot = 100L)),
          !dir.exists("output"), identical(.Random.seed, original_rng))

# Bad/ignored inputs must stop before the existing controller is called.
expect_error <- function(expr, pattern) {
  value <- tryCatch({ force(expr); NULL }, error = identity)
  stopifnot(inherits(value, "error"), grepl(pattern, conditionMessage(value), fixed = TRUE))
}
unknown <- config; unknown$search$prior <- c(1, 1)
expect_error(scope$prepare_aim2_user(unknown), "Unsupported or missing Aim 2 fields in search")
ignored <- config; ignored$run$rng_registry_dir <- "not_used_registry"
expect_error(scope$prepare_aim2_user(ignored), "local_preview does not use")
ignored <- config; ignored$run$validation_seed <- 2026110602L
expect_error(scope$prepare_aim2_user(ignored), "local_preview does not use")
stopifnot(!dir.exists("output"), identical(.Random.seed, original_rng))

calls <- list()
scope$.aim2_user$runner$prepare_aim2 <- function(config, preparation_file, mode) {
  calls$prepare <<- list(config = config, preparation_file = preparation_file,
                         mode = mode, cwd = getwd())
  "prepared_without_computation"
}
scope$.aim2_user$runner$run_aim2 <- function(plan_dir, resume) {
  calls$run <<- list(plan_dir = plan_dir, resume = resume, cwd = getwd())
  "ran_mock_dispatch_only"
}
stopifnot(identical(scope$prepare_aim2_user(config), "prepared_without_computation"),
          identical(calls$prepare$mode, "local_preview"),
          identical(calls$prepare$config$run$output_dir, file.path(scratch, "output")),
          identical(calls$prepare$cwd, original_wd), identical(getwd(), scratch))

stopifnot(dir.create("registry"), dir.create("plan"))
saveRDS(list(test_only = TRUE), "preparation.rds")
formal_config <- scope$aim2_config("formal_output", calibration_seed = 2026110601L,
  eta_grid = (90:99) / 100, theta_U_grid = seq(.35, .60, by = .05),
  R_calibration = 2000L, R_validation = 5000L, B = 1000L, B_boot = 1000L,
  rng_registry_dir = "registry", validation_seed = 2026110602L)
stopifnot(identical(scope$prepare_aim2_user(formal_config, mode = "formal",
                                          preparation_file = "preparation.rds"),
                    "prepared_without_computation"),
          identical(calls$prepare$mode, "formal"),
          identical(calls$prepare$config$run$rng_registry_dir,
                    normalizePath("registry")),
          identical(calls$prepare$preparation_file, normalizePath("preparation.rds")),
          identical(scope$run_aim2_user("plan", resume = TRUE), "ran_mock_dispatch_only"),
          identical(calls$run$plan_dir, normalizePath("plan")),
          isTRUE(calls$run$resume), identical(calls$run$cwd, original_wd),
          identical(getwd(), scratch))

scope$.aim2_user$runner$run_aim2 <- function(...) stop("intentional mock error")
error <- tryCatch(scope$run_aim2_user("plan"), error = identity)
stopifnot(inherits(error, "error"), grepl("intentional mock error", conditionMessage(error)),
          identical(getwd(), scratch))
stopifnot(inherits(tryCatch(scope$run_aim2_user("plan", resume = 1), error = identity), "error"),
          identical(.Random.seed, original_rng),
          identical(entry_hash, unname(tools::md5sum(entry))),
          identical(legacy_hash, unname(tools::md5sum(legacy))),
          identical(helper_hash, unname(tools::md5sum(helper))))
setwd(original_wd)
unlink(scratch, recursive = TRUE)
cat("PASS: Aim 2 definitions, configuration and mocked dispatch; zero searches/trials.\n")
