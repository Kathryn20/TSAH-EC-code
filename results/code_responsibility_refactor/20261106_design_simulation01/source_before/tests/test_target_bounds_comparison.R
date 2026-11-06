# Deterministic regression of the isolated audit adapter; no generated patients.
.libPaths(c("results/package_smoke/20261103_local01/library", .libPaths()))
source("development/preflight/target_bounds_comparison.R")
ns <- asNamespace("tsahec")
old <- readRDS("results/target_lower_bound_check/eta093_theta045_1a873743cc1b/planning_preparation_1_200.rds")
cfg <- old$config
xs <- 29:44
# Nonmonotone probabilities: the unrestricted minimum is 2, but moving the
# floor to 3 must choose 4 (rather than clamp 2 to 3). Equality must qualify.
values <- c(.20, .45, .10, .70, .30)
prep <- array(rep(values, each = length(xs)), c(length(xs), 5L, 1L))
builders <- .bounds_lookup_builders(ns, prep, xs, 1:5, .93, cfg)
build <- function(grid, theta = .45) {
  do.call(builders$build_design_target_map,
    c(cfg[c("n_S", "r_L", "r_U", "experimental_prior", "control_prior", "theta_L")],
      list(eta = .93, theta_U = theta, candidates = grid)))
}
a <- build(1:5)
b <- build(3:5)
c <- build(5L)
d <- build(1L)
e <- build(1:5, .75)
stopifnot(all(a$mapping$M == 2L), all(b$mapping$M == 4L),
          all(c$mapping$M == 0L), all(d$mapping$M == 0L),
          all(e$mapping$M == 0L), all(b$mapping$max_PreP == .70),
          all(c$mapping$status == "target_size_infeasible_within_grid"))
empty_prep <- prep * 0
empty_builders <- .bounds_lookup_builders(ns, empty_prep, xs, 1:5, .93, cfg)
f <- do.call(empty_builders$build_design_target_map,
  c(cfg[c("n_S", "r_L", "r_U", "experimental_prior", "control_prior", "theta_L")],
    list(eta = .93, theta_U = .45, candidates = 1:5)))
stopifnot(all(f$mapping$M == 0L), all(f$mapping$status == "post_continuation_futility"))
# Source/config mismatch must stop rather than become a statistical zero.
bad <- try(builders$predictive_probability(67L, 41L, 2L, c(9, 11), .93, c(1, 1)), silent = TRUE)
stopifnot(inherits(bad, "try-error"))
bad <- try(builders$predictive_probability(68L, 41L, 2L, c(9, 11), .94, c(1, 1)), silent = TRUE)
stopifnot(inherits(bad, "try-error"))
cat("PASS: exact threshold equality, nonmonotone within-grid minima, M=0 statuses and input mismatch stops.\n")
cat("New patients/trials/bootstrap: 0/0/0.\n")
