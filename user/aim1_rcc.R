# Aim 1 RCC entry. Sourcing defines functions only; it does not prepare or run.
# Requires the accepted b5ae76e tsahec installation and its original Validation.
.aim1_rcc_root <- local({
  entry <- NULL
  for (frame in rev(sys.frames())) {
    for (key in c("ofile", "file")) {
      candidate <- frame[[key]]
      if (is.character(candidate) && length(candidate) == 1L && !is.na(candidate) &&
          basename(candidate) == "aim1_rcc.R" && file.exists(candidate)) {
        entry <- normalizePath(candidate, mustWork = TRUE)
        break
      }
    }
    if (!is.null(entry)) break
  }
  if (is.null(entry)) stop("Source user/aim1_rcc.R from the maintained checkout.")
  dirname(dirname(entry))
})
sys.source(file.path(.aim1_rcc_root, "R/simulation/aim1_rcc_engine.R"), envir = environment())
sys.source(file.path(.aim1_rcc_root, "R/simulation/aim1_rcc.R"), envir = environment())
