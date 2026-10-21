# TSAH-EC-code

Code and simulations for the Two-Stage Adaptive Hybrid with External Controls (TSAH-EC) design.

## Design overview

Adapted from Section 2 (Design Overview) of the Overleaf manuscript.

TSAH-EC is a seamless two-stage trial organized into three design modules. The clinical stages describe patient enrollment: Stage 1 is a single-arm experimental cohort, and Stage 2, if reached, is a hybrid randomized controlled trial (RCT). The modules describe when evidence is generated, when the Stage 2 plan is selected, and when that plan is executed and analyzed. Before trial initiation, the historical source, external-control (EC) selection and use rules, recruitment adaptations, and final analysis are prespecified. ECs therefore inform the design prospectively rather than being added after outcomes are examined.

### Module 1: Stage 1 evidence and interim decision

Stage 1 enrolls $n_S$ experimental patients and applies the prespecified response-count rule. The trial stops for futility, stops with a benchmark-based early positive program decision, or continues to Stage 2 planning. If the trial continues, the observed number of Stage 1 responders and baseline covariates inform Module 2.

### Module 2: Post-continuation Stage 2 design planning

Module 2 occurs after the Stage 1 lock and before Stage 2 enrollment. The observed number of Stage 1 responders is first used to select and fix $M$, which defines both the Stage 2 experimental enrollment target and the control-information target. Effective EC information is then predicted to determine the initial randomized concurrent-control (CC) target, $n_{CC}^{\mathrm{plan}}$. The resulting $M:n_{CC}^{\mathrm{plan}}$ ratio defines the initial concealed Stage 2 allocation plan.

### Module 3: Stage 2 hybrid RCT implementation and confirmation

Stage 2 begins under the initial allocation plan. At the prespecified enrollment fraction $\kappa$, an outcome-blind reassessment uses baseline data from accrued experimental (E) and CC patients to lock the unique EC set and determine whether a one-way capped CC top-up is needed. Enrollment continues to $n_E=M$ and $n_{CC}=n_{CC}^{\mathrm{final}}$, followed by follow-up and database lock.

After database lock, the final analysis combines randomized CCs with locked ECs reweighted toward the complete Stage 2 randomized population to estimate the primary average treatment effect (ATE) risk difference. If no ECs were locked or EC use is ruled out under the prespecified criteria, the analysis uses randomized CCs alone.
