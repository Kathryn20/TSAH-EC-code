# Pilot regression tests; run from repository root, no external writes.
source("R/load_aim1.R")
source("development/pilots/lock_timing.R")
source("development/pilots/lock_timing_summary.R")
source("development/pilots/lock_timing_exhibits.R")
require_prototype_dependencies()
fails <- function(expr) inherits(try(force(expr), silent = TRUE), "try-error")
near <- function(x, y) isTRUE(all.equal(x, y, tolerance = 1e-10, check.attributes = FALSE))

# Exact 1/2, exact 2/3, all-CC, no assignments remaining, and an overshoot.
a <- lt_metrics(10, c(5,5,5,5,5), c(8,8,10,10,6), c(3,3,3,5,4),
  c(5,7,5,5,9), c(5,2,5,0,1))
stopifnot(near(a$post_CC_fraction, c(.5, 2/3, 1, NA, 5/9)),
  near(a$P_CC_gt_E, c(0,1,1,NA,1)), near(a$P_CC_gt_2E, c(0,0,1,NA,0)),
  near(a$P_I_below_M, c(0,1,0,1,0)), near(a$P_I_below_90pct_M, c(0,0,0,1,0)),
  lt_moments(a, names(a))$n_with_remaining == 4L,
  fails(lt_metrics(10, 4, 5, 3, 3, 2)), fails(lt_metrics(10, 4, 5, 5, 5, 2)),
  fails(lt_metrics(10, 4, 11, 3, 5, 2)), fails(lt_metrics(10, 4, 8, 3, 5, NA_real_)))

# Gaps in the support, endpoints, duplicate logits, truncation, singleton and empty support.
h <- c(-2, -1, -1, -.5, 0, 1, 1.5, 2)
for (ref in list(c(-1,1), c(0,0), c(4,5), c(-1,0,.5,.75,2))) {
  for (radius in c(0,.25,.5,1)) {
    use <- prototype_support_indices(ref, h, radius)
    w <- exp(h[use])
    if (length(w)) {
      q <- quantile(w, c(.01,.99), names = FALSE, type = 7)
      w <- pmax(q[1], pmin(w, q[2]))
    }
    stopifnot(near(.lt_draw(ref, h, exp(h), radius),
                   if (length(w)) sum(w)^2 / sum(w^2) else 0))
  }
}

cfg <- lt_config()
jobs <- lt_streams(3, cfg$seed)
stopifnot(identical(jobs, lt_streams(3, cfg$seed)),
          !identical(jobs[[1]], jobs[[2]]))
errors <- numeric(3)
for (i in seq_along(jobs)) {
  d <- generate_prototype_data(cfg, jobs[[i]])
  ref <- lt_plan(d, cfg, jobs[[i]]$planning_prediction)
  fast <- lt_plan(d, cfg, jobs[[i]]$planning_prediction, "cached")
  errors[i] <- max(abs(ref$draws$ess - fast$draws$ess))
  stopifnot(ref$n_cc_plan == fast$n_cc_plan, errors[i] < 1e-9,
            near(ref$ec_credit, fast$ec_credit), ref$status == fast$status)
}
message("3 x 1,000 draws: max absolute ESS difference ", max(errors))

# Full 12-cell trajectories under the reference and cached predictor. Compare
# paired contrasts to a direct within-replicate calculation after reversing order.
set.seed(830)
before <- .Random.seed
cfg$B <- 16L
y <- lt_one(1L, jobs[[1]], cfg)
x <- lt_one(1L, jobs[[1]], cfg, "cached")
stopifnot(near(x, y))
z <- rbind(x, lt_one(2L, jobs[[2]], cfg, "cached"))
stopifnot(identical(before, .Random.seed))
out <- lt_summarize(z[24:1, ], 2)
est <- out$landmarks
dif <- out$paired_contrasts
d <- with(z, final_CC[kappa == .7 & shift_SD == 1] - final_CC[kappa == .3 & shift_SD == 1])
i <- dif$kappa_difference == "0.7-0.3" & dif$shift_SD == 1
stopifnot(nrow(est) == 12, nrow(dif) == 12, near(dif$final_CC[i], mean(d)),
  near(dif$mcse_final_CC[i], sd(d) / sqrt(2)),
  near(est$change_in_shortfall_risk, est$shortfall_introduced - est$shortfall_avoided),
  fails(lt_check(z[-1, ], 2)), fails(lt_check(rbind(z[-1, ], z[2, ]), 2)))
bad <- z
bad$remaining_CC[1] <- bad$remaining_CC[1] + 1
stopifnot(fails(lt_check(bad, 2)))
bad <- z
bad$forecast_ESS[1] <- bad$forecast_ESS[1] + 1
stopifnot(fails(lt_check(bad, 2)))

# Generated exhibits should work for a small run, with no manuscript dependencies.
local({
  tab <- tempfile(fileext = ".tex")
  fig <- tempfile(fileext = ".pdf")
  on.exit(unlink(c(tab, fig)))
  lt_table(est[12:1, ], tab)
  lt_figure(est, fig)
  stopifnot(sum(grepl(" & 0\\.[357]0 & ", readLines(tab))) == 12L,
            file.size(fig) > 0, identical(readChar(fig, 4L), "%PDF"))
})

fixture <- "results/aim1_current_debug/20261118_pair02"
stopifnot(fails(lt_saved(fixture)), fails(lt_saved(fixture, "kappa_030", TRUE)))
debug <- lt_saved(fixture, allow_fixture = TRUE)
stopifnot(debug$test_only, debug$replicates == 1, debug$kappa == .5,
          debug$planned_CC == 34L, debug$E_at_lock == 79L)
message("PASS: source parity, strict boundaries, seeded pairing, corruption checks, fixture gate.")
