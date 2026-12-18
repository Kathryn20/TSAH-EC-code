# Usage from repository root: Rscript development/pilots/run_lock_timing.R OUT N CORES B ENGINE [SEED]
source("R/load_aim1.R")
source("development/pilots/lock_timing.R")
require_prototype_dependencies()
args <- commandArgs(trailingOnly = TRUE)
if (!length(args) %in% 5:6) stop("Give new OUT directory, N, CORES, B, reference|cached, [SEED].")
out <- args[1]
n <- as.numeric(args[2])
nc <- as.numeric(args[3])
cfg <- lt_config(if (length(args) == 6L) as.numeric(args[6]) else 746128903L, as.numeric(args[4]))
engine <- match.arg(args[5], c("cached", "reference"))
prototype_count(n, "N", 2L)
prototype_count(nc, "CORES", 1L)
if (.Platform$OS.type == "windows" && nc > 1) stop("Use CORES=1 on Windows.")
jobs <- lt_streams(n, cfg$seed)
states <- unlist(lapply(jobs, function(j) vapply(j, paste, character(1L), collapse = ":")),
                 use.names = FALSE)
stopifnot(!anyDuplicated(states))
dirs <- c("exports/TSAH-EC-aim1-launch/TSAH-EC-aim1-launch/prior_rng",
          "results/aim1_current_debug/20261118_pair02/known_RCC_reservations")
prior <- list.files(dirs, pattern = "rng_schedule[.]csv$", full.names = TRUE)
if (length(prior) < 5) stop("Need the five prior RNG schedules. See LOCK_TIMING.md.")
counts <- vapply(prior, function(path) {
  x <- read.csv(path, colClasses = "character")
  if (!nrow(x) || is.null(x$rng_state) || anyNA(x$rng_state) || any(states %in% x$rng_state))
    stop("Bad or overlapping RNG registry: ", path)
  nrow(x)
}, integer(1))
if (file.exists(out) || !dir.create(out)) stop("Use a NEW output directory with an existing parent.")
save_csv <- function(x, name) write.csv(x, file.path(out, name), row.names = FALSE)
save_csv(data.frame(replicate_id = rep(seq_len(n), each = length(jobs[[1]])),
  component = names(jobs[[1]]), rng_state = states), "rng_schedule.csv")
save_csv(data.frame(path = prior, n_checked = counts, md5 = unname(tools::md5sum(prior))),
         "registries.csv")
paths <- unique(c(tsah_source_files("aim1"), "development/pilots/lock_timing.R",
                  "development/pilots/run_lock_timing.R"))
save_csv(data.frame(path = paths, md5 = unname(tools::md5sum(paths))), "source_md5.csv")
meta <- list(analysis = cfg$run_type, replicates = n, cores = nc, forecast_engine = engine,
  seed = cfg$seed, B = cfg$B, M = cfg$M, n_S = cfg$n_S, x = cfg$x, n_H = cfg$n_H,
  lambda = cfg$lambda, rho_min = cfg$rho_min, xi = cfg$xi, runtime = .aim1_runtime(),
  kappa = c(.3,.5,.7), X5_raw_shift = c(0,.1,.25,.50), X5_SD = .25,
  outcomes = FALSE, bootstrap = FALSE, clinical_review = FALSE,
  interpretation = "Synthetic baseline diagnostic only. Not an Aim 1 production run.")
jsonlite::write_json(meta, file.path(out, "run.json"), pretty = TRUE, auto_unbox = TRUE)
start <- proc.time()[3L]
chunks <- split(seq_len(n), ceiling(seq_len(n) / max(16L, 8L * nc)))
res <- vector("list", length(chunks))
for (b in seq_along(chunks)) {
  idx <- chunks[[b]]
  block <- parallel::mclapply(idx, function(i) lt_one(i, jobs[[i]], cfg, engine),
    mc.cores = nc, mc.set.seed = FALSE)
  ok <- vapply(block, function(x) is.data.frame(x) && nrow(x) == 12L, logical(1))
  if (!all(ok)) stop("Incomplete block ", b, ": ", as.character(block[[which(!ok)[1]]]))
  res[[b]] <- do.call(rbind, block)
  saveRDS(res[[b]], file.path(out, sprintf("block-%05d.rds", b)))
  message(sprintf("Complete %d/%d, %.1fs", max(idx), n, proc.time()[3L] - start))
}
save_csv(do.call(rbind, res), "replicates.csv")
capture.output(sessionInfo(), file = file.path(out, "session.txt"))
