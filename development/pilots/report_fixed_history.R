# Rebuild the complete fixed-history panel only. Never summarize partial chunks.
source("R/load_aim1.R")
source("development/pilots/lock_timing.R")
source("development/pilots/lock_timing_summary.R")
source("development/pilots/fixed_history.R")
source("development/pilots/fixed_planning.R")
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 2L) stop("Give the completed run and a NEW directory for summaries.")
run <- args[1L]
out <- args[2L]
meta <- jsonlite::read_json(file.path(run,"run.json"), simplifyVector = TRUE)
x <- read.csv(file.path(run, "paired_records.csv"), stringsAsFactors = FALSE)
stopifnot(meta$M == 155L, identical(meta$description,"Synthetic fixed-history diagnostic; no endpoints"),
  nrow(x) == 72L * meta$n, setequal(x$pool,c("P10","P50","P90")),
  setequal(x$context,c("pre","post")), setequal(meta$kappas,c(.3,.5,.7)),
  setequal(meta$shifts,c(0,.4,1,2)), meta$unit == .25, meta$n_H == 300,
  meta$n_S == 70, meta$x == 42, meta$lambda == .50, meta$rho_min == .10,
  !anyDuplicated(x[c("pool","context","replicate_id","shift_SD","kappa")]))
panels <- split(x, list(x$context,x$pool))
stopifnot(length(panels) == 6L)
ans <- lapply(panels, function(v) {
  if (v$context[1] == "post") stopifnot(length(unique(v$forecast_ESS)) == 1L)
  z <- fh_summary(v, meta$n, meta$M, meta$kappas, meta$shifts)
  lapply(z, function(a) data.frame(pool = v$pool[1], context = v$context[1], a))
})
cells <- do.call(rbind, lapply(ans, "[[","cells"))
timing <- do.call(rbind, lapply(ans, "[[","contrasts"))
stopifnot(nrow(cells)==72L, nrow(timing)==72L,
  isTRUE(all.equal(cells$over_limit, cells$P_CC_gt_E)))
compare <- function(lhs, rhs, label) {
  a <- panels[[lhs]]
  b <- panels[[rhs]]
  fields <- c("replicate_id","shift_SD","kappa")
  ord <- function(v) v[order(v$replicate_id,v$shift_SD,v$kappa),]
  keys <- c("planned_CC","final_CC","topup_size","P_CC_gt_E","P_CC_gt_2E",
    "P_I_below_M","mean_shortfall","planonly_P_I_below_M","post_CC_fraction","excess")
  a <- fh_derive(ord(a),meta$M)
  b <- fh_derive(ord(b),meta$M)
  stopifnot(all(a[fields]==b[fields]))
  d <- a[keys] - b[keys]
  rows <- lapply(split(seq_len(nrow(d)),list(a$shift_SD,a$kappa)), function(i)
    data.frame(contrast = label, shift_SD = a$shift_SD[i[1]], kappa = a$kappa[i[1]],
               lt_moments(d[i,],keys)))
  do.call(rbind,rows)
}
pairs <- list()
for (p in c("P10","P50","P90"))
  pairs[[p]] <- compare(paste0("post.",p),paste0("pre.",p),paste0(p,":post-pre"))
for (ctx in c("pre","post"))
  for (pair in list(c("P50","P10"),c("P90","P10"),c("P90","P50"))) {
    label <- paste0(ctx,":",pair[1],"-",pair[2])
    pairs[[label]] <- compare(paste0(ctx,".",pair[1]),paste0(ctx,".",pair[2]),label)
  }
if (file.exists(out) || !dir.create(out)) stop("Use a new summary directory.")
emit <- function(a, name) write.csv(a,file.path(out,name),row.names=FALSE)
emit(cells,"cells.csv")
emit(timing,"paired_timing.csv")
emit(do.call(rbind,pairs),"paired_panels.csv")
message("Verified ",nrow(x)," rows across ",meta$n," independent replicate IDs.")
