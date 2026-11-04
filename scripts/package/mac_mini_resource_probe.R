# Standalone engineering probe for the installed tsahec package on macOS.
# Run with Rscript --vanilla mac_mini_resource_probe.R.

measure_context <- function(n, output) {
  get_kernel <- function(name) getFromNamespace(name, "tsahec")
  scenarios <- lapply(c(H0 = "H0", H1 = "H1"), tsahec::prepare_simulation_scenario)
  start <- proc.time()[["elapsed"]]
  schedule <- get_kernel("make_production_component_streams")(2026110401L, n, "calibration")
  make_reservoir <- get_kernel("make_stage2_reservoir")
  reservoirs <- lapply(names(scenarios), function(s) {
    lapply(schedule$streams[[s]], function(stream) {
      make_reservoir(200L, scenarios[[s]], stream)
    })
  })
  names(reservoirs) <- names(scenarios)
  context <- list(purpose = "resource_probe", test_only = TRUE,
                  streams = schedule$streams, rng_schedule = schedule$schedule,
                  shared_reservoirs = reservoirs)
  prepare_seconds <- proc.time()[["elapsed"]] - start

  signature <- get_kernel(".simulation_signature")
  hash_seconds <- replicate(3L, system.time(signature(context))[["elapsed"]])
  serialized_bytes <- length(serialize(context, NULL, version = 3L))
  write_rds <- get_kernel(".batch4_rds")
  path <- file.path(output, "probe_context.rds")
  write_seconds <- system.time(write_rds(context, path))[["elapsed"]]
  replace_seconds <- system.time(write_rds(context, path))[["elapsed"]]
  stopifnot(identical(readRDS(path), context))

  metrics <- data.frame(
    reservoirs = 2L * n, prepare_seconds = prepare_seconds,
    object_bytes = as.numeric(object.size(context)), serialized_bytes = serialized_bytes,
    rds_bytes = file.info(path)$size, hash_seconds_median = median(hash_seconds),
    write_seconds = write_seconds, replace_seconds = replace_seconds
  )
  utils::write.csv(metrics, file.path(output, "metrics.csv"), row.names = FALSE)
  print(metrics, row.names = FALSE)
  cat("PASS: resource probe RDS round-trip\n")
}

run_probes <- function() {
  if (!identical(Sys.info()[["sysname"]], "Darwin")) stop("This probe expects macOS time -l.")
  script_arg <- grep("^--file=", commandArgs(), value = TRUE)
  stopifnot(length(script_arg) == 1L)
  script <- normalizePath(sub("^--file=", "", script_arg), mustWork = TRUE)
  root <- Sys.getenv("TSAHEC_PROBE_DIR", file.path(path.expand("~"),
    "tsahec_runs", "preflight_checks"))
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  root <- normalizePath(root, mustWork = TRUE)
  rscript <- file.path(R.home("bin"), "Rscript")

  cat("Before probes\n")
  system2("/usr/bin/memory_pressure", "-Q")
  system2("/usr/sbin/sysctl", "vm.swapusage")
  for (n in c(10L, 50L)) {
    output <- tempfile("resource_probe_", tmpdir = root)
    stopifnot(dir.create(output))
    log <- file.path(output, "resource.log")
    cat("\nOutput directory: ", output, "\n", sep = "")
    status <- system2("/usr/bin/time",
      c("-l", shQuote(rscript), "--vanilla", shQuote(script),
        "--worker", as.character(n), shQuote(output)),
      stdout = log, stderr = log, env = paste0("TMPDIR=", shQuote(output)))
    cat(readLines(log, warn = FALSE), sep = "\n")
    if (status != 0L) stop("Resource probe failed. See ", log, call. = FALSE)
  }
  cat("\nAfter probes\n")
  system2("/usr/sbin/sysctl", "vm.swapusage")
}

args <- commandArgs(trailingOnly = TRUE)
if (length(args) == 0L) {
  run_probes()
} else if (length(args) == 3L && identical(args[[1L]], "--worker") &&
           args[[2L]] %in% c("10", "50")) {
  measure_context(as.integer(args[[2L]]), normalizePath(args[[3L]], mustWork = TRUE))
} else {
  stop("Run this script without arguments to execute both bounded resource probes.")
}
