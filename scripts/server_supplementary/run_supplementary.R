#!/usr/bin/env Rscript
# CLI dispatch only. Scientific rules and R4000 qualification remain in the engine.
args <- commandArgs(TRUE)
if (!length(args) || !args[[1L]] %in% c("preview", "prepare", "run", "status", "collect")) {
  stop("Use run_supplementary.R preview|prepare|run BATCH_ID|status|collect.")
}
entry <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE))
if (length(entry) != 1L) stop("Execute this entry with Rscript --vanilla.")
# R may encode spaces in its --file argument. Preserve a literal ~+~ path when
# it already exists; decode only when needed to locate the actual script.
if (!file.exists(entry)) {
  decoded <- gsub("~+~", " ", entry, fixed = TRUE)
  if (!file.exists(decoded)) stop("Cannot locate the executed supplementary entry: ", entry)
  entry <- decoded
}
entry <- normalizePath(entry, mustWork = TRUE)
project <- dirname(dirname(dirname(entry)))
source(file.path(project, "user/supplementary_rcc.R"))
source(file.path(dirname(entry), "supplementary_config.R"))
command <- args[[1L]]
if (command == "run") {
  if (length(args) != 2L || !grepl("^[1-9][0-9]*$", args[[2L]]) ||
      as.numeric(args[[2L]]) > 120L) stop("Supply one frozen batch ID from 1 through 120.")
} else if (length(args) != 1L) stop("Unexpected extra CLI arguments.")
switch(command,
  preview = print(supplementary_rcc_preview(supplementary_inputs()), row.names = FALSE),
  prepare = print(prepare_supplementary_rcc(supplementary_inputs())),
  run = run_supplementary_rcc_batch(supplementary_output_dir(), as.integer(args[[2L]])),
  status = print(supplementary_rcc_status(supplementary_output_dir()), row.names = FALSE),
  collect = collect_supplementary_rcc(supplementary_output_dir())
)
