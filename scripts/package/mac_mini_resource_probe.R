# Standalone engineering probe for the installed tsahec package on macOS.
# Run with Rscript --vanilla mac_mini_resource_probe.R [--full-capacity].

measure_context <- function(n, output) {
  get_kernel <- function(name) getFromNamespace(name, "tsahec")
  scenarios <- lapply(c(H0 = "H0", H1 = "H1"), tsahec::prepare_simulation_scenario)
  engineering_seed <- if (n == 2000L) 2026110402L else 2026110401L
  start <- proc.time()[["elapsed"]]
  schedule <- get_kernel("make_production_component_streams")(engineering_seed, n, "calibration")
  make_reservoir <- get_kernel("make_stage2_reservoir")
  reservoirs <- lapply(names(scenarios), function(s) {
    lapply(schedule$streams[[s]], function(stream) {
      make_reservoir(200L, scenarios[[s]], stream)
    })
  })
  names(reservoirs) <- names(scenarios)
  stopifnot(length(reservoirs) == 2L, all(lengths(reservoirs) == n))
  context <- list(purpose = "resource_probe", test_only = TRUE,
                  engineering_seed = engineering_seed,
                  streams = schedule$streams, rng_schedule = schedule$schedule,
                  shared_reservoirs = reservoirs)
  prepare_seconds <- proc.time()[["elapsed"]] - start

  signature <- get_kernel(".simulation_signature")
  hash_seconds <- replicate(3L, system.time(signature(context))[["elapsed"]])
  serialized_bytes <- length(serialize(context, NULL, version = 3L))
  write_rds <- get_kernel(".batch4_rds")
  path <- file.path(output, "probe_context.rds")
  write_seconds <- system.time(write_rds(context, path))[["elapsed"]]
  original_bytes <- file.info(path)$size
  replace_seconds <- system.time(write_rds(context, path))[["elapsed"]]
  readback_seconds <- system.time(stopifnot(identical(readRDS(path), context)))[["elapsed"]]
  rds_bytes <- file.info(path)$size

  metrics <- data.frame(
    reservoirs = 2L * n, engineering_seed = engineering_seed, prepare_seconds = prepare_seconds,
    object_bytes = as.numeric(object.size(context)), serialized_bytes = serialized_bytes,
    rds_bytes = rds_bytes, replace_two_copies_bytes = original_bytes + rds_bytes,
    hash_seconds_median = median(hash_seconds), write_seconds = write_seconds,
    replace_seconds = replace_seconds, readback_seconds = readback_seconds,
    trials = 0L, bootstrap_draws = 0L, formal_simulation = 0L
  )
  utils::write.csv(metrics, file.path(output, "metrics.csv"), row.names = FALSE)
  print(metrics, row.names = FALSE)
  cat("PASS: resource probe RDS round-trip\n")
}

run_probes <- function(sizes, prefix) {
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
  for (n in sizes) {
    output <- tempfile(prefix, tmpdir = root)
    stopifnot(dir.create(output))
    log <- file.path(output, "resource.log")
    cat("\nOutput directory: ", output, "\n", sep = "")
    status <- system2("/usr/bin/time",
      c("-l", shQuote(rscript), "--vanilla", shQuote(script),
        "--worker", as.character(n), shQuote(output)),
      stdout = log, stderr = log,
      env = c("LC_ALL=C", paste0("TMPDIR=", shQuote(output))))
    lines <- readLines(log, warn = FALSE)
    cat(lines, sep = "\n")
    if (status != 0L) stop("Resource probe failed. See ", log, call. = FALSE)
    rss_pattern <- "^[[:space:]]*([0-9]+)[[:space:]]+maximum resident set size[[:space:]]*$"
    rss_line <- grep(rss_pattern, lines, value = TRUE)
    if (length(rss_line) != 1L) stop("Missing peak RSS in ", log, call. = FALSE)
    peak_rss <- as.numeric(sub(rss_pattern, "\\1", rss_line))
    stopifnot(is.finite(peak_rss), peak_rss > 0)
    metrics_file <- file.path(output, "metrics.csv")
    metrics <- utils::read.csv(metrics_file)
    metrics$peak_rss_bytes <- peak_rss
    utils::write.csv(metrics, metrics_file, row.names = FALSE)
    cat("Metrics with peak RSS: ", metrics_file, "\n", sep = "")
  }
  cat("\nAfter probes\n")
  system2("/usr/sbin/sysctl", "vm.swapusage")
}

args <- commandArgs(trailingOnly = TRUE)
if (length(args) == 0L) {
  run_probes(c(10L, 50L), "resource_probe_")
} else if (identical(args, "--full-capacity")) {
  run_probes(2000L, "resource_full_capacity_")
} else if (length(args) == 3L && identical(args[[1L]], "--worker") &&
           args[[2L]] %in% c("10", "50", "2000")) {
  measure_context(as.integer(args[[2L]]), normalizePath(args[[3L]], mustWork = TRUE))
} else {
  stop("Run without arguments for bounded probes, or use --full-capacity for 4000 reservoirs.")
}
