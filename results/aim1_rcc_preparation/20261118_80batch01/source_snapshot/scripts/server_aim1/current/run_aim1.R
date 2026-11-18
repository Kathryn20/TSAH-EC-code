#!/usr/bin/env Rscript
# CLI dispatch only; the shared engine owns methods, pairing and inference.
args <- commandArgs(TRUE)
if (!length(args) || !args[[1L]] %in% c("preview", "prepare", "run", "status", "collect")) {
  stop("Use run_aim1.R preview|prepare|run BATCH_ID|status|collect.")
}
entry <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE))
if (length(entry) != 1L) stop("Execute this CLI with Rscript --vanilla.")
entry <- normalizePath(entry, mustWork = TRUE)
project <- dirname(dirname(dirname(dirname(entry))))
source(file.path(project, "user/aim1_rcc.R"))
source(file.path(dirname(entry), "aim1_config.R"))
command <- args[[1L]]
if (command == "run") {
  if (length(args) != 2L || !grepl("^[1-9][0-9]*$", args[[2L]])) {
    stop("Supply one frozen batch ID, 1--80.")
  }
} else if (length(args) != 1L) stop("Unexpected extra CLI arguments.")

switch(command,
  preview = print(aim1_rcc_preview(aim1_rcc_inputs()), row.names = FALSE),
  prepare = print(prepare_aim1_rcc(aim1_rcc_inputs())),
  run = run_aim1_rcc_batch(aim1_rcc_output_dir(), as.integer(args[[2L]])),
  status = print(aim1_rcc_status(aim1_rcc_output_dir()), row.names = FALSE),
  collect = collect_aim1_rcc(aim1_rcc_output_dir())
)
