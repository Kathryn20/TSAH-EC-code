# Rscript development/pilots/report_lock_timing.R RUN_DIR NEW_REPORT_DIR [PYTHON_RESULTS_DIR]
source("R/load_aim1.R")
source("development/pilots/lock_timing.R")
source("development/pilots/lock_timing_summary.R")
source("development/pilots/lock_timing_exhibits.R")
args <- commandArgs(trailingOnly = TRUE)
if (!length(args) %in% 2:3) stop("Give RUN_DIR, NEW_REPORT_DIR and optional PYTHON_RESULTS_DIR.")
run <- args[1]
out <- args[2]
meta <- jsonlite::read_json(file.path(run, "run.json"), simplifyVector = TRUE)
stopifnot(identical(meta$analysis, "exploratory_fixed_input_baseline_only"),
  meta$M == 155, !meta$outcomes, !meta$bootstrap)
x <- read.csv(file.path(run, "replicates.csv"), stringsAsFactors = FALSE)
z <- lt_summarize(x, meta$replicates)
if (file.exists(out) || !dir.create(out)) stop("Supply a new report directory.")
for (k in names(z)) {
  write.csv(z[[k]], file.path(out, paste0(k, ".csv")), row.names = FALSE)
  if (length(args) == 3L) {
    key <- if (k == "landmarks") "kappa" else "kappa_difference"
    check <- lt_compare(z[[k]], file.path(args[3], paste0(k, ".csv")), key)
    write.csv(check, file.path(out, paste0("compare_", k, ".csv")), row.names = FALSE)
  }
}
timing <- file.path(out, "timing")
stopifnot(dir.create(timing))
lt_figure(z$landmarks, file.path(timing, "landmarks.pdf"))
lt_table(z$landmarks, file.path(timing, "landmark-table.tex"))
message("Complete: ", nrow(x), " paired cell records; no patients or endpoints in the report.")
