source("R/design/planning_helpers.R")
source("R/design/target_size_planning.R")

# Noninteger beta shapes: symmetry and complementary-event identities.
stopifnot(abs(posterior_superiority(.6, .4, .6, .4) - .5) < 1e-8)
p <- posterior_superiority(30.6, 19.4, 4.5, 5.5)
reverse <- integrate(function(z) dbeta(z, 4.5, 5.5) * pbeta(z, 30.6, 19.4),
                     0, 1, rel.tol = 1e-10)$value
stopifnot(abs(p + reverse - 1) < 1e-8)

# Minimal prespecified expansion: m=1 fails, m=2 qualifies.
curve <- vapply(1:6, function(m) predictive_probability(49,30,m,c(.45,.55),.95), numeric(1))
stopifnot(curve[2] > curve[1])
threshold <- (curve[1] + curve[2])/2
expanded <- select_target_size(49,30,c(.45,.55),.95,threshold,1,
                               theta_L=0, M_cap=2)
stopifnot(expanded$M==2, expanded$config$expansion)

# Exercise every continuation count with deliberately tiny illustrative
# inputs. These are algebra checks, NOT estimates for the scientific design.
tm <- build_target_map(5,1,4,c(1,1),c(1,1),.8,0,.01,1:4)
stopifnot(identical(tm$mapping$x, c(2L,3L)))
pending <- evaluate_target_map(tm,.45,.60,.05)
stopifnot(pending$status=="pending_stage2_probabilities", is.na(pending$admissible))
q <- data.frame(x=tm$mapping$x, M=tm$mapping$M, q0=.04, q1=.85)
q$q0[q$M==0] <- q$q1[q$M==0] <- 0
evaluated <- evaluate_target_map(tm,.45,.60,.05,q,"SYNTHETIC formula validation only")
# Direct enumeration over every Stage 1 count is an independent check
# of the probability decomposition, including early stops.
direct <- function(p,response_col) {
  sum(vapply(0:5,function(x) {
    positive <- if(x>=4) 1 else if(x<=1) 0 else q[[response_col]][match(x,q$x)]
    dbinom(x,5,p)*positive
  },numeric(1)))
}
stopifnot(abs(evaluated$P_pos0-direct(.45,"q0"))<1e-12,
          abs(evaluated$P_pos1-direct(.60,"q1"))<1e-12)

# A continuation path with M=0 contributes no positive decision and its
# entire alternative mass remains in beta2; never drop it from denominators.
zero_map <- tm
zero_map$mapping$M[1] <- 0
q_zero <- q[-1,]
zero <- evaluate_target_map(zero_map,.45,.60,.05,q_zero,"SYNTHETIC zero-path check")
stopifnot(zero$mapping$q0[1]==0, zero$mapping$q1[1]==0,
          abs(zero$beta2-sum(dbinom(c(2,3),5,.60)*c(1,1-q_zero$q1)))<1e-12)
bad_q <- q; bad_q$M[1] <- bad_q$M[1]+1
stopifnot(inherits(try(evaluate_target_map(tm,.45,.60,.05,bad_q,"test"),silent=TRUE),"try-error"))
cat("Section 4 prior, expansion, mapping, pending-calibration and path-decomposition checks passed.\n")
