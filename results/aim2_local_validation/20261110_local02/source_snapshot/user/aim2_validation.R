# Local independent Validation entry. Loading only defines user functions.
# Qualified evidence -> frozen rule -> independent plan -> results.
.aim2_validation_root <- local({
  entry <- NULL
  for (frame in rev(sys.frames())) {
    for (name in c("ofile", "file")) {
      path <- frame[[name]]
      if (is.character(path) && length(path) == 1L && !is.na(path) &&
          basename(path) == "aim2_validation.R" && file.exists(path)) {
        entry <- normalizePath(path, mustWork = TRUE)
        break
      }
    }
    if (!is.null(entry)) break
  }
  if (is.null(entry)) stop("Source user/aim2_validation.R from the maintained source tree.")
  dirname(dirname(entry))
})
sys.source(file.path(.aim2_validation_root, "R/simulation/aim2_validation_user.R"),
           envir = environment())
