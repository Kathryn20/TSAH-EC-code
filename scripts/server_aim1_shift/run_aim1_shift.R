#!/usr/bin/env Rscript
# Dispatch only; no execution occurs when the user loader is sourced.
args <- commandArgs(TRUE)
if (!length(args) || !args[[1L]] %in% c("preview", "prepare", "run", "status", "collect")) {
  stop("Use run_aim1_shift.R preview|prepare|run BATCH_ID|status|collect.")
}
entry <- sub("^--file=", "", grep("^--file=", commandArgs(), value = TRUE))
if (length(entry) != 1L) stop("Execute this entry with Rscript --vanilla.")
if (!file.exists(entry)) {
  decoded <- gsub("~+~", " ", entry, fixed = TRUE)
  if (!file.exists(decoded)) stop("Cannot locate the executed X5-shift entry.")
  entry <- decoded
}
entry <- normalizePath(entry, mustWork = TRUE)
project <- dirname(dirname(dirname(entry)))
source(file.path(project, "user/aim1_shift_rcc.R"))
source(file.path(dirname(entry), "aim1_shift_config.R"))
command <- args[[1L]]
if (command == "run") {
  if (length(args) != 2L || !grepl("^[1-9][0-9]*$", args[[2L]]) ||
      as.numeric(args[[2L]]) > 40L) stop("Supply one frozen batch ID from 1 through 40.")
} else if (length(args) != 1L) stop("Unexpected extra CLI arguments.")
switch(command,
  preview = print(aim1_shift_rcc_preview(aim1_shift_inputs()), row.names = FALSE),
  prepare = print(prepare_aim1_shift_rcc(aim1_shift_inputs())),
  run = run_aim1_shift_rcc_batch(aim1_shift_output_dir(), as.integer(args[[2L]])),
  status = print(aim1_shift_rcc_status(aim1_shift_output_dir()), row.names = FALSE),
  collect = collect_aim1_shift_rcc(aim1_shift_output_dir())
)
