# Create standard package sources from the maintained repository modules.
# Usage: Rscript --vanilla scripts/package/stage_tsahec.R REPO NEW_PACKAGE_DIR SOURCE_METADATA
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 3L) stop("Supply repository, new package directory and source metadata directory.")
root <- normalizePath(args[[1L]], mustWork = TRUE)
destination <- args[[2L]]
metadata <- normalizePath(args[[3L]], mustWork = TRUE)
if (file.exists(destination)) stop("Package staging directory already exists.")

manifest <- new.env(parent = baseenv())
sys.source(file.path(root, "R", "source_manifest.R"), manifest)
# The manifest is the only module inventory. User controllers, tests and pilots
# remain source-side tools rather than being imported into the package namespace.
scopes <- c("simulation", "design", "calibration", "validation", "production",
            "aim1", "package", "all")
module_paths <- lapply(scopes, function(scope) {
  paths <- manifest$tsah_source_files(scope)
  paths[startsWith(paths, "R/") & grepl("^R/[^/]+/", paths)]
})
names(module_paths) <- scopes
module_paths$all <- module_paths$package
paths <- sort(module_paths$package)
if (!all(unlist(module_paths) %in% paths) || anyDuplicated(basename(paths))) {
  stop("Package source scopes are inconsistent.")
}

# The commit identifies the canonical modules, which are checked byte-for-byte
# against its Git blob IDs before any package-only adapters are applied.
commit <- readLines(file.path(metadata, "commit.txt"))
if (length(commit) != 1L || !grepl("^[a-f0-9]{40}$", commit)) stop("Invalid source commit.")
tree <- utils::read.delim(file.path(metadata, "tree.tsv"), header = FALSE,
                          col.names = c("path", "sha"), colClasses = "character")
inputs <- file.path(root, paths)
blobs <- system2("git", c("hash-object", "--", shQuote(inputs)), stdout = TRUE)
if (anyDuplicated(tree$path) || !identical(blobs, tree$sha[match(paths, tree$path)])) {
  stop("Canonical source differs from the supplied commit tree.")
}
maintainer <- read.dcf(file.path(metadata, "maintainer.dcf"), fields = "Maintainer")[[1L]]
if (is.na(maintainer) || !grepl("^.+ <[^<>[:space:]]+@[^<>[:space:]]+>$", maintainer)) {
  stop("Supply a valid maintainer entry for the internal build.")
}

if (!dir.create(destination, recursive = TRUE)) stop("Cannot create package staging directory.")
destination <- normalizePath(destination, mustWork = TRUE)
for (directory in c("R", "man", "inst/source", "inst/provenance")) {
  if (!dir.create(file.path(destination, directory), recursive = TRUE)) {
    stop("Cannot create package subdirectory: ", directory)
  }
}
code_dir <- file.path(destination, "R")
if (!all(file.copy(inputs, code_dir))) stop("Cannot stage package modules.")
adapter <- file.path(root, "scripts", "package", "installed_runtime.R")
if (!file.copy(adapter, code_dir)) stop("Cannot stage installed path adapter.")

edit <- function(file, transform) {
  path <- file.path(code_dir, file)
  lines <- readLines(path)
  writeLines(transform(lines), path, useBytes = TRUE)
}
drop_block <- function(lines, first, last) {
  start <- which(lines == first)
  end <- which(seq_along(lines) >= start & lines == last)[1L]
  if (length(start) != 1L || is.na(end)) stop("Cannot identify package-only adaptation block.")
  lines[-seq.int(start, end)]
}
replace_line <- function(lines, old, new) {
  i <- which(lines == old)
  if (length(i) != 1L) stop("Cannot identify package-only adaptation line: ", old)
  append(lines[-i], new, after = i - 1L)
}
drop_definition <- function(lines, name) {
  expressions <- parse(text = lines, keep.source = TRUE)
  is_definition <- function(expr) is.call(expr) && identical(expr[[1L]], as.name("<-")) &&
    identical(expr[[2L]], as.name(name)) && is.call(expr[[3L]]) &&
    identical(expr[[3L]][[1L]], as.name("function"))
  index <- which(vapply(expressions, is_definition, logical(1)))
  if (length(index) != 1L) stop("Cannot identify package-only function adapter: ", name)
  location <- attr(expressions, "srcref")[[index]]
  lines[-seq.int(location[[1L]], location[[3L]])]
}
edit("runtime_support.R", function(x) drop_block(x, 'if (dir.exists(".prototype-lib")) {', "}"))
edit("calibration_candidates.R", function(x) replace_line(x,
  'source("R/calibration/calibration_contract.R", local = FALSE)', character()))
edit("production_runtime.R", function(x) drop_block(x, ".production_prior_rng_paths <- function() {", "}"))
# Aim 1 source lookup becomes installed-source lookup; its scientific engine is
# unchanged. Remove the repository implementation to avoid load-order overrides.
edit("aim1_plan.R", function(x) drop_definition(x, ".aim1_sources"))
edit("calibration_production.R", function(x) replace_line(x,
  "  prior <- .production_prior_states(prior_rng_schedule_files)", c(
    '  if (identical(mode, "formal_calibration")) {',
    '    .tsahec_check_calibration_registry(prior_rng_schedule_files)',
    '  }',
    "  prior <- .production_prior_states(prior_rng_schedule_files)")))
edit("simulation_audit.R", function(x) {
  start <- which(x == "  git_value <- function(arguments) {")
  end <- which(grepl('worktree_status = git_value', x, fixed = TRUE))
  if (length(start) != 1L || length(end) != 1L || end <= start) {
    stop("Cannot identify legacy Git audit block.")
  }
  append(x[-seq.int(start, end)], c(
    '  package_build <- .tsahec_package_provenance()',
    '  json(package_build, "package_provenance.json")',
    '  json(list(head = list(available = TRUE, output = package_build$source_commit),',
    '            worktree_status = list(available = FALSE, reason = "installed_package")),',
    '       "source_git.json")'), after = start - 1L)
})

installed_files <- c(basename(paths), basename(adapter))
staged <- file.path(code_dir, installed_files)
if (!all(file.copy(staged, file.path(destination, "inst", "source")))) {
  stop("Cannot stage the checksummed installed source bundle.")
}
source_md5 <- setNames(unname(tools::md5sum(staged)), installed_files)
source_manifest <- data.frame(package_file = installed_files,
  canonical_path = c(paths, "scripts/package/installed_runtime.R"),
  canonical_git_blob = c(blobs, NA_character_),
  canonical_md5 = unname(tools::md5sum(c(inputs, adapter))),
  installed_md5 = unname(source_md5))
provenance <- file.path(destination, "inst", "provenance")
utils::write.csv(source_manifest, file.path(provenance, "sources.csv"), row.names = FALSE, na = "")
saveRDS(list(source_commit = commit, source_md5 = source_md5,
  scopes = lapply(module_paths, function(p) c(basename(p), basename(adapter)))),
  file.path(provenance, "build.rds"), version = 3L)

exports <- c("stage1_gate", "build_design_target_map", "freeze_target_map",
  "query_target_size", "prepare_simulation_scenario", "simulate_complete_trial",
  "write_complete_trial_audit", "prepare_trial_batch", "run_trial_batch",
  "read_trial_batch", "summarize_trial_records", "export_table8",
  "prepare_aim1_plan", "run_aim1_replicate",
  "prepare_calibration_candidates", "prepare_hybrid_calibration", "run_hybrid_calibration",
  "freeze_calibration_winner", "check_validation_readiness", "make_independent_validation_plan",
  "run_independent_validation", "read_independent_validation")
writeLines(c("Package: tsahec", "Type: Package", "Title: Two-Stage Adaptive Hybrid Trials with External Controls",
  "Version: 0.1.0", "Author: TSAH-EC research project contributors",
  paste("Maintainer:", maintainer),
  "Description: Design, simulation and reporting for two-stage adaptive hybrid",
  "    randomized trials with external controls. Internal research build.",
  "License: file LICENSE", "Encoding: UTF-8",
  "Depends: R (>= 3.6.0)",
  "Imports: brglm2, detectseparation, jsonlite, parallel, stats, tools, utils",
  paste("Config/tsahec/SourceCommit:", commit)), file.path(destination, "DESCRIPTION"))
writeLines(c("Internal research build. This package does not grant new distribution rights.",
  "Rights in the underlying project remain with their respective holders."),
  file.path(destination, "LICENSE"))
writeLines(c("import(stats)", "import(utils)", paste0("export(", exports, ")")),
           file.path(destination, "NAMESPACE"))
writeLines(c("\\name{tsahec-workflows}", paste0("\\alias{", exports, "}"),
  "\\title{TSAH-EC research workflows}",
  "\\description{Tools for fixed-input four-method evaluation, target-size planning, complete-trial execution, independent validation and Table 8 reporting.}",
  "\\details{Formal calibration and validation require explicit frozen inputs,",
  "source provenance, and the option \\code{tsahec.rng_registry_root} set to",
  "an absolute directory containing the prior RNG schedules. The installed",
  "package does not create patients when loaded.}"), file.path(destination, "man", "tsahec-workflows.Rd"))
cat("Staged", length(paths), "canonical modules plus the installed path adapter in", destination, "\n")
