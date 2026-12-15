# Regression tests for the fixed history pilot and baseline interface.
source("R/load_aim1.R")
source("development/pilots/lock_timing.R")
source("development/pilots/lock_timing_summary.R")
source("development/pilots/fixed_history.R")
source("development/pilots/fixed_planning.R")
require_prototype_dependencies()
fails <- function(expr) inherits(try(force(expr), silent = TRUE), "try-error")
near <- function(x, y) isTRUE(all.equal(x, y, check.attributes = FALSE, tolerance = 1e-10))
set.seed(1234)
old <- .Random.seed
cfg <- lt_config(seed = 551903621L)
bank <- fh_catalog(cfg)
h <- bank$historical$P50
z <- bank$stage1
stopifnot(nrow(bank$catalog) == 101, identical(bank$catalog$rank[match(names(bank$historical),
    bank$catalog$pool)],c(11L,51L,91L)), nrow(z) == 70, nrow(h) == 300,
    fails(fh_prepare(transform(h, Y = 0), z, cfg)),
    fails(fh_prepare(rbind(h,h[1, ]), z, cfg)),
    fails(fh_prepare(h,z[-1, ],cfg)),
    fails(fh_prepare(transform(h, X1 = 2), z,cfg)),
    fails(fh_prepare(transform(h, X2 = NA_real_), z,cfg)),
    fails(fh_plan(h,z)))
jobs <- lt_streams(2L, cfg$seed)
# Changing a historical RNG stream cannot alter a fixed-history trajectory.
# Once Stage 1 is known, changing its stream or the predictive stream cannot either.
p <- fh_prepare(h, z, cfg, "cached")
s <- jobs[[1]]
s[c("historical_baselines","stage1_baselines","planning_prediction")] <-
  jobs[[2]][c("historical_baselines","stage1_baselines","planning_prediction")]
a <- fh_one(p,1L,s,fast=TRUE)
b <- fh_one(p,1L,jobs[[1]],fast=TRUE)
stopifnot(identical(a,b), identical(h, p$historical), identical(z,p$stage1))
# Recreate an original pilot replicate by supplying the exact generated history.
data <- generate_prototype_data(cfg, jobs[[1]])
p0 <- fh_prepare(data$historical[c("id",cfg$covariates)],NULL,cfg,"cached")
orig <- lt_one(1L,jobs[[1]],cfg,"cached")
fixed <- fh_one(p0,1L,jobs[[1]])
stopifnot(near(orig[names(fixed)], fixed))
# Small user-defined grid and a non-default trial size. Reserved seeds are rejected.
draw <- function(n, stage) .prototype_draw_baselines(n, stage)
small <- cfg
small$B <- 8L
small$M <- small$n_cc_cap <- 81L
p2 <- fh_plan(h,z,draw,small,n=2L,kappas=c(.2,.5),shifts=c(-1,1),
              limit=c(2,1),engine="cached")
stopifnot(p2$settings$stage1_fixed, nrow(p2$cells)==4, nrow(p2$contrasts)==2,
          all(p2$cells$over_limit==p2$cells$P_CC_gt_2E),
          fails(fh_plan(h,z,draw,small,n=2L,limit=c(0,1))),
          fails(fh_plan(h,z,draw,small,n=2L,seed=cfg$seed,
                reserved=paste(jobs[[1]][[1]],collapse=":"))))
# Exact boundary and overshoot distinguish pre-existing pressure from top-up.
m <- lt_metrics(10,c(6,6,6,6),c(7,7,9,10),c(3,3,3,6),c(6,7,7,6),c(3,4,4,4))
m$planonly_P_I_below_M <- m$planonly_P_I_below_90pct_M <- m$planonly_mean_shortfall <- 0
g <- fh_derive(m,10)
stopifnot(near(g$excess,c(0,1,3,0)),near(g$additional_excess,c(0,1,1,0)),
          near(g$new_breach,c(0,1,0,NA)),near(g$over_limit,c(0,1,1,NA)))
v <- rbind(a, fh_one(p,2L,jobs[[2]],fast=TRUE))
sm <- fh_summary(v[24:1, ],2L,cfg$M,c(.3,.5,.7),c(0,.4,1,2))
stopifnot(nrow(sm$cells)==12, nrow(sm$contrasts)==12,
          fails(fh_summary(v[-1, ],2L,cfg$M,c(.3,.5,.7),c(0,.4,1,2))),
          near(sm$cells$over_limit, sm$cells$P_CC_gt_E), identical(old,.Random.seed))
# All successes/failures and incomplete grids must not masquerade as precision.
demo <- expand.grid(kappa=c(.3,.5,.7),shift_SD=c(0,.4,1))
demo$replicates <- demo$n_with_remaining <- 400
demo$n_short <- 0
demo$n_over <- rep(c(400,0,2),3)
sc <- fh_screen(demo,.10,.10)
stopifnot(sc$family_size==18, identical(sc$by_timing$all_scenarios_within,c(FALSE,TRUE,TRUE)),
          near(sc$by_timing$worst_allocation[1],1),
          near(sc$by_timing$worst_short[1],1-(.05/18)^(1/400)),
          fails(fh_screen(demo[-1,],.1,.1)), fails(fh_screen(demo,0,.1)),
          fails(fh_screen(transform(demo,n_with_remaining=399),.1,.1)),
          fails(fh_screen(transform(demo,n_over=-1),.1,.1)),
          fails(fh_screen(transform(demo,pool=1:9),.1,.1)))
message("PASS: fixed baselines, native pilot parity, input restrictions, crossed grid, capacity and screens.")
