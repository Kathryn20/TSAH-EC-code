# Fixed database sensitivity panel, separate from any existing Aim 1 plan.
# Rscript development/pilots/run_fixed_history.R NEW_DIR N CORES [cached|reference] [EXTRA_RNG_CSV ...]
source("R/load_aim1.R")
source("development/pilots/lock_timing.R")
source("development/pilots/fixed_history.R")
require_prototype_dependencies()
args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 3) stop("Give new directory, N, CORES, [engine], [extra schedules].")
out <- args[1L]
n <- as.numeric(args[2L])
nc <- as.numeric(args[3L])
prototype_count(n, "replicates", 2L)
prototype_count(nc, "cores", 1L)
if (.Platform$OS.type == "windows" && nc > 1L) stop("Use one core on Windows.")
engine <- if (length(args) >= 4) match.arg(args[4], c("cached","reference")) else "reference"
fast <- engine == "cached"
cfg <- lt_config(seed = 551903621L)
jobs <- lt_streams(n, cfg$seed)
bank <- fh_catalog(cfg)
encode <- function(z) paste(z, collapse = ":")
schedule <- function(i, job, role) data.frame(role = role, replicate_id = i,
  component = names(job), rng_state = vapply(job, encode, character(1)), row.names = NULL)
reserve <- do.call(rbind, c(
  lapply(seq_len(n), function(i) schedule(i, jobs[[i]], "paired")),
  lapply(seq_along(bank$streams), function(i) schedule(i, bank$streams[[i]], "catalog")),
  list(schedule(1L, make_prototype_streams(601286951L)["planning_prediction"], "frozen"))))
stopifnot(!anyDuplicated(reserve$rng_state))
prior <- list.files(c("exports/TSAH-EC-aim1-launch/TSAH-EC-aim1-launch/prior_rng",
  "results/aim1_current_debug/20261118_pair02/known_RCC_reservations"),
  pattern = "rng_schedule[.]csv$", full.names = TRUE)
if (length(prior) < 5L) stop("Missing reservation schedules in checkout.")
if (length(args) > 4L) prior <- c(prior, args[-(1:4)])
counts <- vapply(prior, function(f) {
  s <- read.csv(f, colClasses = "character")$rng_state
  if (!length(s) || anyNA(s) || any(reserve$rng_state %in% s)) stop("Invalid or overlapping schedule.")
  length(s)
}, integer(1))
if (file.exists(out) || !dir.create(out)) stop("Use a new directory with an existing parent.")
emit <- function(x, filename) write.csv(x, file.path(out, filename), row.names = FALSE)
emit(data.frame(file = basename(prior), n = unname(counts), md5 = unname(tools::md5sum(prior))),
     "reg_check.csv")
emit(reserve, "rng_schedule.csv")
emit(bank$catalog, "catalog.csv")
emit(bank$stage1, "synthetic_stage1.csv")
panels <- list()
for (name in names(bank$historical)) {
  h <- bank$historical[[name]]
  emit(h, paste0("synthetic_",name,".csv"))
  panels[[paste0(name,"_pre")]] <- fh_prepare(h, NULL, cfg, engine)
  panels[[paste0(name,"_post")]] <- fh_prepare(h, bank$stage1, cfg, engine)
}
files <- unique(c(tsah_source_files("aim1"), file.path("development/pilots",
  c("lock_timing.R", "fixed_history.R", "run_fixed_history.R"))))
emit(data.frame(file = files, md5 = unname(tools::md5sum(files))), "source_md5.csv")
jsonlite::write_json(list(description = "Synthetic fixed-history diagnostic; no endpoints",
  n = n, mode = engine, cores = nc, planning_draws = cfg$B, M = cfg$M, x = cfg$x,
  n_S = cfg$n_S, n_H = cfg$n_H, rho_min = cfg$rho_min, lambda = cfg$lambda,
  catalog_seed = 65281937L, forecast_seed = 601286951L, paired_seed = cfg$seed,
  kappas = c(.3,.5,.7), shifts = c(0,.4,1,2), unit = .25, runtime = .aim1_runtime()),
  file.path(out, "run.json"), auto_unbox = TRUE, pretty = TRUE)
worker <- function(i) {
  rows <- lapply(names(panels), function(id) {
    a <- fh_one(panels[[id]], i, jobs[[i]], fast = fast)
    data.frame(pool = substr(id, 1, 3), context = substring(id, 5), a)
  })
  do.call(rbind, rows)
}
batches <- split(seq_len(n), ceiling(seq_len(n) / max(8, 4 * nc)))
start <- proc.time()[3]
blocks <- vector("list", length(batches))
for (b in seq_along(batches)) {
  res <- parallel::mclapply(batches[[b]], worker, mc.cores = nc, mc.set.seed = FALSE)
  ok <- vapply(res, function(x) is.data.frame(x) && nrow(x) == 72L, logical(1))
  if (!all(ok)) stop("Incomplete pilot: ", as.character(res[[which(!ok)[1]]]))
  blocks[[b]] <- do.call(rbind, res)
  saveRDS(blocks[[b]], file.path(out, sprintf("chunk-%04d.rds", b)))
  message(sprintf("%d/%d; %.1f seconds", max(batches[[b]]), n, proc.time()[3] - start))
}
emit(do.call(rbind, blocks), "paired_records.csv")
capture.output(sessionInfo(), file = file.path(out, "session.txt"))
