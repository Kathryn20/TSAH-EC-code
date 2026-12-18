# Run from the repository root. Optional argument: path to a completed cells.csv.
source("R/load_aim1.R")
source("development/pilots/lock_timing.R")
source("development/pilots/lock_timing_summary.R")
source("development/pilots/fixed_history.R")
source("development/pilots/fixed_planning.R")
args <- commandArgs(trailingOnly=TRUE)
if (length(args)==0L) {
  require_prototype_dependencies()
  bank <- fh_catalog()
  draw <- function(n,stage) .prototype_draw_baselines(n,stage)
  demo <- fh_plan(bank$historical$P50, bank$stage1, draw, n=3L, shifts=1, engine="reference")
  message("Three paths for checking software only; do not interpret as risk estimates.")
  print(demo$cells[c("shift_SD","kappa","planned_CC","final_CC","n_short","n_over")])
} else {
  stopifnot(length(args)==1L)
  all_cells <- read.csv(args[1L])
  cases <- list(core=c(0,.4,1), stress=c(0,.4,1,2))
  for (label in names(cases)) {
    message(label,": illustrative 10% / 10% limits, separate panel per fixed pool")
    for (id in c("P10","P50","P90")) {
      z <- subset(all_cells, pool==id & context=="post" & shift_SD %in% cases[[label]])
      stopifnot(nrow(z)==3L*length(cases[[label]]))
      print(data.frame(pool=id,fh_screen(z,.10,.10)$by_timing),digits=4,row.names=FALSE)
    }
  }
}
