# Restore the byte-identical binary audit snapshot from its text transport copy.
# No simulation is run. Existing differing files are never overwritten.
source("R/common/runtime_support.R")
source("R/design/design_config.R")
args <- commandArgs(trailingOnly = TRUE)
target <- if (length(args)) args[1L] else {
  "results/fixed_input_prototype/seed_20261026/replicate.rds"
}
manifest <- read.csv("results/fixed_input_prototype/seed_20261026/artifact_manifest.csv")
expected <- manifest$md5[manifest$file == "replicate.rds"]
if (length(expected) != 1L) stop("Audit manifest has no unique RDS checksum.")
if (file.exists(target)) {
  if (unname(tools::md5sum(target)) != expected) {
    stop("Existing RDS differs from the recorded audit; it was not overwritten.")
  }
  cat("Existing audit RDS is byte-verified:", target, "\n")
} else {
  if (!requireNamespace("jsonlite", quietly = TRUE)) {
    stop("Install prototype dependencies before decoding the audit transport.")
  }
  encoded <- paste(readLines("results/prototype_delivery/replicate_20261026.rds.base64",
                            warn = FALSE), collapse = "")
  temporary <- tempfile(fileext = ".rds")
  writeBin(jsonlite::base64_dec(encoded), temporary)
  if (unname(tools::md5sum(temporary)) != expected) {
    unlink(temporary)
    stop("Decoded RDS checksum differs from the original audit.")
  }
  dir.create(dirname(target), recursive = TRUE, showWarnings = FALSE)
  if (!file.copy(temporary, target, overwrite = FALSE)) stop("Cannot save decoded RDS.")
  unlink(temporary)
  cat("Restored byte-verified audit RDS:", target, "\n")
}
