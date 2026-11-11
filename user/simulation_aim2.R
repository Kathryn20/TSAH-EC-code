# Historical installed-package compatibility entry (n68 profile).
# Current manuscript workflows start in user/aim2_calibration.R and
# user/aim2_validation.R. This retained entry does not adopt new defaults.
# Loading only defines the archived API; existing saved plans keep their version.

.aim2_user_root <- local({
  entry <- NULL
  for (frame in rev(sys.frames())) {
    for (name in c("ofile", "file")) {
      path <- frame[[name]]
      if (is.character(path) && length(path) == 1L && !is.na(path) &&
          basename(path) == "simulation_aim2.R" && file.exists(path)) {
        entry <- normalizePath(path, mustWork = TRUE); break
      }
    }
    if (!is.null(entry)) break
  }
  if (is.null(entry)) stop("Source user/simulation_aim2.R from the maintained source tree.")
  root <- dirname(dirname(entry))
  if (!file.exists(file.path(root, "R/simulation/aim2_user_runtime.R"))) {
    stop("Aim 2 source tree is incomplete.")
  }
  root
})
sys.source(file.path(.aim2_user_root, "R/simulation/aim2_user_runtime.R"),
           envir = environment())
