# Load the isolated Stage 2 X5-shift study; loading allocates no RNG or data.
.aim1_shift_root <- local({
  entry <- NULL
  for (frame in rev(sys.frames())) for (name in c("ofile", "file")) {
    candidate <- frame[[name]]
    if (is.character(candidate) && length(candidate) == 1L && !is.na(candidate) &&
        basename(candidate) == "aim1_shift_rcc.R" && file.exists(candidate)) {
      entry <- normalizePath(candidate, mustWork = TRUE)
    }
  }
  if (is.null(entry)) stop("Source user/aim1_shift_rcc.R from its deployment.")
  dirname(dirname(entry))
})
.aim1_rcc_root <- .aim1_shift_root
for (.shift_module in c("R/simulation/aim1_rcc_engine.R", "R/simulation/aim1_rcc.R",
    "R/reporting/aim1_shift_tables.R", "R/simulation/aim1_shift_rcc.R")) {
  sys.source(file.path(.aim1_shift_root, .shift_module), envir = environment())
}
rm(.shift_module)
