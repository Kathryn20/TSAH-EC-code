# Run only H0/H1 R5 per paired profile: (B,bootstrap)=(20,20),(50,100),(100,100).
# Optional arguments: NEW_ROOT [resume]. No new seed selection or rule search.
args <- commandArgs(trailingOnly = TRUE)
root <- if (length(args)) args[[1L]] else file.path("results", "batch4_pilots",
  paste0("runtime_", format(Sys.time(), "%Y%m%dT%H%M%SZ", tz = "UTC")))
command <- c("scripts/run/run_batch4_pilots.R", root, "runtime",
             if (length(args) >= 2L) args[[2L]] else character())
status <- system2(file.path(R.home("bin"), "Rscript"), shQuote(command))
if (status != 0L) stop("Runtime pilot stopped; inspect its retained task/error snapshots.")
