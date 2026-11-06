# Independent numerical checks, run from repository root.
source("R/design/planning_helpers.R")

# Compare the beta-function sum against adaptive integration, including
# priors with shape parameters below one and extreme future counts.
for (case in list(c(31, 100, .45, 80.55), c(91, 60, 45.45, 55.55),
                  c(181, 20, 150.45, .55), c(31, 170, 150.45, .55))) {
  a <- case[1]; b <- case[2]; c <- case[3]; d <- case[4]
  calculated <- posterior_superiority(a, b, c, d)
  reference <- integrate(function(z) {
    dbeta(z, a, b) * pbeta(z, c, d)
  }, 0, 1, rel.tol = 1e-10, abs.tol = 1e-12)$value
  stopifnot(abs(calculated - reference) < 1e-9)
}

# Small candidate size: integrate beta posterior draws independently of
# the beta-binomial mass expression used by the implementation.
m <- 3L; n_S <- 49L; x <- 30L; eta <- 0.95
e_mass <- vapply(0:m, function(s) integrate(function(p) {
  dbinom(s, m, p) * dbeta(p, 31, 20)
}, 0, 1)$value, numeric(1))
c_mass <- vapply(0:m, function(t) integrate(function(p) {
  dbinom(t, m, p) * dbeta(p, .45, .55)
}, 0, 1, subdivisions = 1000L, rel.tol = 1e-9)$value, numeric(1))
reference <- 0
for (s in 0:m) for (t in 0:m) {
  pop <- integrate(function(z) {
    dbeta(z, 31 + s, 20 + m - s) * pbeta(z, .45 + t, .55 + m - t)
  }, 0, 1, rel.tol = 1e-10)$value
  if (pop >= eta) reference <- reference + e_mass[s + 1] * c_mass[t + 1]
}
stopifnot(abs(reference - predictive_probability(n_S, x, m, c(.45, .55), eta)) < 1e-8)

# Check supplied-input rejection and inclusive threshold selection.
stopifnot(inherits(try(predictive_probability(49, 50, 80, c(.45, .55), .95),
                      silent = TRUE), "try-error"))
p <- predictive_probability(49, 30, 3, c(.45, .55), .95)
stopifnot(select_target_size(49, 30, c(.45, .55), .95, p, 3)$M == 3)
cat("Independent planning probability checks passed.\n")

# Helpers may also be called directly: reject invalid counts and shapes.
invalid_calls <- list(
  quote(beta_binomial_mass(-1, 1, 1)),
  quote(beta_binomial_mass(1.5, 1, 1)),
  quote(beta_binomial_mass(NA_real_, 1, 1)),
  quote(beta_binomial_mass(3, 0, 1)),
  quote(beta_binomial_mass(3, Inf, 1)),
  quote(beta_binomial_mass(3, c(1, 2), 1)),
  quote(beta_binomial_mass(3, "1", 1)),
  quote(posterior_superiority(.6, .4, "1", 1)),
  quote(posterior_superiority(.6, .4, numeric(0), numeric(0)))
)
for (call in invalid_calls) {
  stopifnot(inherits(try(eval(call), silent = TRUE), "try-error"))
}
stopifnot(identical(beta_binomial_mass(0, 1, 1), 1))

# Verify nonfinite/out-of-range integration output cannot escape checks.
# Override integration only in an isolated copy, without altering the real
# numerical calculation or the global environment.
for (bad_value in c(NaN, Inf, -.01, 1.01)) {
  isolated <- new.env(parent = environment(posterior_superiority))
  isolated$integrate <- local({
    value <- bad_value
    function(...) list(value = value, message = "OK", abs.error = 0)
  })
  f <- posterior_superiority
  environment(f) <- isolated
  stopifnot(inherits(try(f(.6, .4, .45, .55), silent = TRUE), "try-error"))
}
cat("Direct-input and integration-output checks passed.\n")
