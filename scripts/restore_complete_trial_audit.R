# Restore the original RDS bytes carried as text in the GitHub delivery.
# No trial generation, model fitting or readRDS/evaluation is performed.
if (dir.exists(".prototype-lib")) {
  .libPaths(unique(c(normalizePath(".prototype-lib"), .libPaths())))
}
if (!requireNamespace("jsonlite", quietly = TRUE)) stop("Install the project dependencies first.")
args <- commandArgs(trailingOnly = TRUE)
packet <- if (length(args)) args[[1L]] else "results/complete_trial_debug/seed_20261026"
transport <- if (length(args) >= 2L) args[[2L]] else {
  file.path("results", "complete_trial_delivery", basename(normalizePath(packet, mustWork = TRUE)))
}
manifest <- utils::read.csv(file.path(packet, "artifact_manifest.csv"), stringsAsFactors = FALSE)
if (!all(c("file", "bytes", "md5") %in% names(manifest)) || anyDuplicated(manifest$file)) {
  stop("Use the original complete-trial artifact manifest.")
}
rows <- manifest[grepl("\\.rds$", manifest$file), , drop = FALSE]
if (!nrow(rows) || any(basename(rows$file) != rows$file) || any(!nzchar(rows$file))) {
  stop("Manifest must identify safe RDS filenames in this packet.")
}
for (i in seq_len(nrow(rows))) {
  row <- rows[i, , drop = FALSE]
  destination <- file.path(packet, row$file)
  if (file.exists(destination)) {
    if (!identical(unname(tools::md5sum(destination)), row$md5)) {
      stop("Refusing to overwrite an existing different RDS: ", destination)
    }
    cat("Verified existing:", row$file, "\n")
    next
  }
  encoded <- file.path(transport, paste0(row$file, ".base64"))
  if (!file.exists(encoded)) stop("Missing RDS transport: ", encoded)
  bytes <- jsonlite::base64_dec(paste(readLines(encoded, warn = FALSE), collapse = ""))
  temporary <- tempfile("complete-trial-rds-", fileext = ".rds")
  writeBin(bytes, temporary)
  if (length(bytes) != row$bytes ||
      !identical(unname(tools::md5sum(temporary)), row$md5)) {
    unlink(temporary)
    stop("Transport does not match the original RDS manifest: ", row$file)
  }
  copied <- file.copy(temporary, destination, overwrite = FALSE)
  unlink(temporary)
  if (!copied || !identical(unname(tools::md5sum(destination)), row$md5)) {
    stop("Could not restore the verified RDS without overwriting: ", row$file)
  }
  cat("Restored byte-identical:", row$file, "\n")
}
