# D1: pure Stage 1 response-count rule. No DGP, EC operations or calibration.

# Purpose: validate the explicit Stage 1 cohort size and decision boundaries.
# Input: n_S >= 1 and integer 0 <= r_L < r_U <= n_S.
# Output: invisible TRUE; invalid declarations raise an ordinary input error.
# Manuscript: template.tex (df9e585), Section 3, lines 444-459.
validate_stage1_rule <- function(n_S, r_L, r_U) {
  count <- function(value, name, lower = 0L) {
    if (!is.numeric(value) || is.complex(value) || length(value) != 1L ||
        !is.finite(value) || value != floor(value) || value < lower ||
        value > .Machine$integer.max) {
      stop(name, " must be one finite integer >= ", lower, call. = FALSE)
    }
  }
  count(n_S, "n_S", 1L)
  count(r_L, "r_L")
  count(r_U, "r_U", 1L)
  if (r_L >= r_U || r_U > n_S) {
    stop("Require 0 <= r_L < r_U <= n_S.", call. = FALSE)
  }
  invisible(TRUE)
}

# Purpose: apply the benchmark-based Stage 1 gate without changing any rule.
# Input: observed integer response count x and explicit n_S/r_L/r_U.
# Output: a typed list with decision, continuation flag and early-positive flag.
# Stage 2 rejection/ATE decisions are not assigned by this function.
# Manuscript: template.tex (df9e585), Section 3, lines 446-461.
stage1_gate <- function(x, n_S, r_L, r_U) {
  validate_stage1_rule(n_S, r_L, r_U)
  if (!is.numeric(x) || is.complex(x) || length(x) != 1L ||
      !is.finite(x) || x != floor(x) || x < 0 || x > n_S) {
    stop("x must be one finite integer in 0:n_S.", call. = FALSE)
  }
  decision <- if (x <= r_L) "futility" else if (x >= r_U) {
    "early_positive"
  } else "continue"
  structure(list(
    x = as.integer(x), n_S = as.integer(n_S),
    r_L = as.integer(r_L), r_U = as.integer(r_U), decision = decision,
    is_continuation = identical(decision, "continue"),
    early_positive = identical(decision, "early_positive"),
    phi_stage1_positive = as.integer(identical(decision, "early_positive")),
    interpretation = if (decision == "early_positive") {
      "Benchmark-based early positive program decision; not a comparative ATE conclusion."
    } else if (decision == "futility") {
      "Stage 1 futility stop; Stage 2 is not initiated."
    } else {
      "Proceed to the prespecified target-size mapping; Stage 2 is not yet initiated."
    }
  ), class = "tsah_stage1_gate")
}
