# From repository root: Rscript --vanilla development/planner/build_example.R PATH_TO_COMPLETED_RUN NEW.csv
# Export only synthetic summary cells. No identifiers or endpoint data.
source("R/load_aim1.R")
source("development/pilots/lock_timing.R")
source("development/pilots/lock_timing_summary.R")
source("development/pilots/fixed_history.R")
source("development/pilots/fixed_planning.R")
args <- commandArgs(trailingOnly=TRUE)
stopifnot(length(args)==2L,!file.exists(args[2L]))
meta <- jsonlite::read_json(file.path(args[1],"run.json"),simplifyVector=TRUE)
stopifnot(meta$M==155,meta$n==400,meta$paired_seed==551903621,meta$forecast_seed==601286951,
          meta$catalog_seed==65281937,meta$n_S==70,meta$n_H==300,meta$planning_draws==1000,
          meta$rho_min==.1,meta$x==42,meta$lambda==.5,meta$unit==.25)
x <- read.csv(file.path(args[1],"paired_records.csv"))
stopifnot(nrow(x)==28800L, setequal(x$pool,c("P10","P50","P90")),setequal(x$context,c("pre","post")))
f <- function(v) {
  s <- fh_summary(v,400L,155L,c(.3,.5,.7),c(0,.4,1,2))$cells
  if (v$context[1]=="post") stopifnot(length(unique(v$forecast_ESS))==1)
  stopifnot(all(s$n_with_remaining==400))
  keep <- c("shift_SD","kappa","replicates","n_with_remaining","planned_CC","final_CC",
            "topup_size","mean_shortfall","n_short","n_over","p90_extra_CC","n_fallback")
  data.frame(pool=v$pool[1],context=v$context[1],s[keep],
             n_plan=round(400*s$planonly_P_I_below_M),n_twice=round(400*s$P_CC_gt_2E))
}
out <- do.call(rbind,lapply(split(x,list(x$pool,x$context)),f))
stopifnot(nrow(out)==72L)
write.csv(out,args[2],row.names=FALSE)
