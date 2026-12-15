# Supplementary RCC entry. Loading defines interfaces without preparing a run.
.supplementary_root <- local({
  entry <- NULL
  for (frame in rev(sys.frames())) {
    for (key in c("ofile", "file")) {
      candidate <- frame[[key]]
      if (is.character(candidate) && length(candidate) == 1L && !is.na(candidate) &&
          basename(candidate) == "supplementary_rcc.R" && file.exists(candidate)) {
        entry <- normalizePath(candidate, mustWork = TRUE)
        break
      }
    }
    if (!is.null(entry)) break
  }
  if (is.null(entry)) stop("Source user/supplementary_rcc.R from the supplementary deployment.")
  dirname(dirname(entry))
})
# Preserve the accepted Aim 1 helpers and the original R4000 authority bridge.
.aim1_rcc_root <- .supplementary_root
for (.supplementary_module in c("R/simulation/aim1_rcc_engine.R",
    "R/simulation/aim1_rcc.R", "R/reporting/supplementary_tables.R",
    "R/simulation/supplementary_rcc.R")) {
  sys.source(file.path(.supplementary_root, .supplementary_module), envir = environment())
}
rm(.supplementary_module)
