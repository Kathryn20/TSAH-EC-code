# Local Calibration entry. Sourcing defines functions without preparing a run.
# Configure -> prepare -> run -> read. Current execution mode is local_debug.
.aim2_calibration_root <- local({
  entry <- NULL
  for (frame in rev(sys.frames())) {
    for (name in c("ofile", "file")) {
      path <- frame[[name]]
      if (is.character(path) && length(path) == 1L && !is.na(path) &&
          basename(path) == "aim2_calibration.R" && file.exists(path)) {
        entry <- normalizePath(path, mustWork = TRUE)
        break
      }
    }
    if (!is.null(entry)) break
  }
  if (is.null(entry)) stop("Source user/aim2_calibration.R from the maintained source tree.")
  dirname(dirname(entry))
})
sys.source(file.path(.aim2_calibration_root, "R/simulation/aim2_calibration_user.R"),
           envir = environment())
