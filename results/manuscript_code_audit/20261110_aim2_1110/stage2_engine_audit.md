> Initial module findings and scoped fixes. Final disposition is recorded in docs/code_review/MANUSCRIPT_CODE_AUDIT_1110_ZH.md.

# Stage 2 engine audit against manuscript 1110

Scope: read-only review of D3-D6, matching comparator and Stage 2 execution adapter,
followed by the parent-authorized minimal primary-CI correction and pure arithmetic test.
No patient generation, Source PS fit, bootstrap draw or trial execution was performed.
Basis: uploaded PDF1110, Sections 5, 6, 7.1/7.2, Supplement S3/S3.1/S4;
Overleaf remote commit 3d0b1ae7003dbf4a1f31d1f49696b991903c23bb,
canonical snapshot `/private/tmp/tsahec_review_1110/manuscript.tex`.

## Material findings

1. **Confirmed local primary-CI mismatch; corrected narrowly.**
   Manuscript Section6.3 lines918-931 defines CI_(1-2alpha)=ATE +/- z_(1-alpha)*SE,
   and says Stage2 success is equivalent to a positive lower bound. PDF physical
   pages22-23 and Table6 footnote repeat this convention. At alpha=.05 it is90%.
   Before correction, local `R/design/final_analysis.R:414-442` used qnorm(.975)
   and ci_level=.95 for primary ci_lower/ci_upper, with separate ci90 aliases.
   GitHub main before this review already used the manuscript critical value.
   ATE, SE, p-value and phi2 were unaffected by the local reporting drift;
   primary interval width and coverage summaries were affected.
   Correction: primary `ci_critical <- critical`, nominal metadata
   `ci_level=1-2*config$alpha_star`; retain existing explicit ci90 aliases so local
   result readers keep their field contract. Original local source is preserved in
   `results/manuscript_code_audit/20261110_aim2_1110/before/R/design/final_analysis.R`.
   Do not rewrite saved95% results or claim their old coverage used90%.
   The prior-local95% assertions in tests/test_prototype_analysis.R were updated
   under parent authorization; its fitting/bootstrap cases were not executed.
   Downstream reporting metadata alignment remains in parent scope.

2. **Stale current-reference labeling (parent planning scope).**
   `R/design/design_reference.R:1-25` calls itself the current manuscript reference,
   yet has nS68/gates28,45/priorC9,11/M140:200/theta.35:.60/x41 and commitdf9e585.
   It is not the deliberately legacy prototype_config() contract. Current new-task
   profile was updated by the parent with an explicit legacy_20261026 branch;
   the pure42-check profile suite verifies current/legacy separation. Old
   frozen objects retain their original provenance.

3. **No additional confirmed statistical mismatch in D3-D6 was found statically.**
   This is evidence of formula/path correspondence, not operating-characteristic
   calibration, independent validation, or proof of software correctness.

## Function inventory and correspondence

All paths below are relative to the repository root. Line references describe
current inspected files; the CI source correction shifts later lines by one.

| Module / functions | Purpose, inputs and outputs | Manuscript / verdict |
|---|---|---|
| source_ps.R `.prototype_capture_fit()` (4), `.prototype_fit_check()` (26) | Capture library numerical attempts, validate finite full-rank fits and preserve ordinary software errors | S3.1; corresponds; fixed regex classifier remains library-error heuristic |
| source_ps.R `fit_prototype_source()` (47) | Baseline trial/history frames -> six-main-effect logistic SourcePS, MLE then one AS_mean/Firth retry; retains all predictors and duplicate rows | 5.1, S3.1; corresponds |
| source_ps.R `prototype_source_scores()` (140) | Fitted baseline-only source model + new baselines -> row-aligned logit/probabilities without clipping | 5.1/5.3/6.2; corresponds |
| source_ps.R `source_odds_weights()` (162) | Source fit + EC rows -> odds, 1%/99% winsorized weights, bounds, normalized-stable Kish ESS | 5.2,6.2,S3; corresponds |
| source_ps.R `prototype_balance()` (194) | Trial/EC baselines+weights -> weighted mean differences and absolute SMD; no exclusion | S3; empirical unweighted variance denominator n matches text |
| ec_information.R `prototype_baseline_view()` (8) | Validated frame -> id and X1-X6 only, strips Y/arm/labels | 5.1/5.3 outcome-blind boundary; corresponds |
| ec_information.R `prototype_support_radius()` (16) | Trial/history source logits -> 0.2*pooled within-group SD | 5.1,S3; exact centered-sum-of-squares formula |
| ec_information.R `prototype_support_indices()` (40) | Predicted/accrued logits, history logits, radius -> history rows satisfying BOTH range and nearest-radius rules | 5.1 equation636-640; corresponds, no cap at M |
| ec_information.R `prototype_cc_requirement()` (58) | M,rho_min,nonnegative credit -> max(ceil(rho_min*M),ceil(M-credit)) | 5.2/5.3; corresponds |
| ec_information.R `prototype_summarize_ess()` (76) | Exactly B requested draws incl genuine empty ESS0 -> xi quantile; any unavailable draw causes numerical fallback | 5.2,S3.1; corresponds, type7 is fixed implementation convention |
| ec_information.R `plan_ec_information()` (95) | nS actual Stage1 baselines, original history,M,config,prediction stream -> all draws/IDs, PlanningESS, recruitment credit, CC plan,status | 5.1/5.2,S3; corresponds |
| design_recruitment.R `.validate_design_recruitment_inputs()` (8), `.validate_design_assignments()` (25) | Validate immutable quotas, E/CC labels and cap | 5.3; ordinary invalid-input errors |
| design_recruitment.R `design_initial_allocation()` (37) | M,initialCC,stream -> uniform shuffle of exact E and CC labels | 5.3; corresponds |
| design_recruitment.R `design_checkpoint_index()` (48) | Labels,M,initialCC,kappa -> FIRST index with both arm-specific ceil thresholds | 5.3; corresponds; arm overshoot allowed |
| design_recruitment.R `design_recruitment_state()` (63), `.validate_design_recruitment_state()` (90) | Assignment history and fixed targets -> checked counts/remaining quotas/trigger state | 5.3; corresponds |
| design_recruitment.R `design_next_assignment()` (115) | State,remaining queue,review-complete assertion -> next assignment/state or explicit pause | 5.3; cannot pass checkpoint without reassessment |
| design_recruitment.R `design_remaining_allocation()` (163) | First-checkpoint state,finalCC,separate stream -> shuffled remaining quotas preserving all prior assignments | 5.3; corresponds |
| design_recruitment.R `.resolve_operational_ec_review()` (195) | Screened baseline-only pool and explicit record/provider -> eligibility/reason/IDs/stage/blinding declaration | 5.3,S3; ordinary missing/provider errors stop, no invented clinical threshold |
| design_recruitment.R `reassess_lock_topup()` (284) | First accrued E+CC cohort,original history,initialCC,M,review -> refit/screen/review/weights/ESS,immutable lock,eligibility,capped finalCC | 5.3,S3.1; corresponds |
| final_analysis.R `mix_prototype_ate()` (7) | Binary E/CC/EC outcomes,positiveweights,rho_min -> normalized EC mean,KishESS,cappedmix,ATE | 6.2; exact formulas |
| final_analysis.R `prototype_empty_bootstrap()` (50), `prototype_empty_final_weights()` (55) | Stable typed empty result tables | Engineering only, no statistical rule |
| final_analysis.R `validate_prototype_analysis_data()` (61) | Completed E/CC and lockedEC,config -> checked binary data,exact E=M,CC floor/cap,disjoint uniqueIDs | 6.1/6.2; corresponds |
| final_analysis.R `resolve_prototype_final_review()` (102) | LockedIDs,operationaleligibility,independent final declaration -> final eligibility without reselecting members | 6.2,S3; public locked wrapper requires explicit record; lower legacy analyzer keeps clearly tagged old synthetic assumption |
| final_analysis.R `prototype_hybrid_estimate()` (204) | Complete randomized baselines+lockedEC -> final refit/weights/ESS/mixing/point | 6.2; no Stage1 data, no treatmentPS on EC |
| final_analysis.R `bootstrap_prototype_ate()` (231) | Fixed completed data/config,stream,branch -> strata-resample indices,all attempted estimates,SE/failure | 6.3,S3.1; duplicate resamples retained, no EC reselection |
| final_analysis.R `analyze_stage2()` (306) | Completed data,config,independent hybrid/CC streams,eligibility,finalreview -> point/inference/branch/decision/evidence | 6.2/6.3,S3.1; primaryCI local drift corrected as above |
| final_analysis.R `analyze_locked_stage2()` (467 before correction) | Above plus exact lockedIDs,M,finalCC target -> strict review/count/membership checks then analysis | 6.2/6.3; corresponds |
| matching_selector.R `.matching_ec_indices()` (3) | Ref scores,historyscores/IDs,radius -> one nearest within-inclusive-caliper match per ref and unique pool | S4; replacement, deterministic ID tie-break, no separate range restriction |
| matching_planning.R `aim1_matching_plan()` (8) | Shared fitted Normal bank,unchanged history/config -> matching pools/weights/ESS/CC target | S4; only screening changes |
| stage2_implementation.R `implement_stage2()` (26) | Baseline candidate sequence/history,plan,config,allocation streams -> checkpoint,lock,topup,completed cohort | 5.3; design/data separation; outcome-blind synthetic review explicit in adapter |
| stage2_implementation.R `prototype_ec_review()` (9) | Old synthetic approval helper | No live call found under R/,development/,tests/ by rg; removal candidate only if complete loader/API compatibility checked |
| stage2_comparators.R `aim1_implement_matching()` (7) | Same implementation contract with scoped matching selector injection | S4; no global rule mutation |
| stage2_comparators.R `aim1_implement_planning_only()` (41) | Shared support plan and exact initial labels -> completed recruitment,then full-cohort screen/review/lock,no topup | 7.2; corresponds, op ESS NA and lock ESS separate |

## Formula/path checks

- The working source fit uses trial=1/history=0, all six covariates and intercept.
  Standardizing columns is an affine parameterization of the same main-effects
  logistic model; Firth/mean-bias-reduced logistic retains that model.
- Normal reference-prior prediction is exactly sigma²=(nS-1)*s²/chi²_(nS-1),
  mu|sigma²~Normal(meanZ,sigma²/nS), followed by all M normals sharing that pair.
  Future scores are conditionally independent given the pair, not marginally
  independent. The radius is calculated once before the B loop.
- Empty history bypasses fitting and draws, yields measured ESS0/credit0/CC=M.
  Unavailable prediction/weights retain NA ESS and all failure metadata, credit0
  and CC=M. Failed draws are not discarded or relabeled empty.
- Operational source model uses accrued E+CC baselines versus all history.
  The first simultaneous thresholds are ceil(kappa*M) and ceil(kappa*initialCC).
  IDs are locked after explicit review before resumed allocation.
- FinalCC=min(cap,max(accruedCC,initialCC,requiredCC)); M,existing labels and
  initial commitment cannot decrease. Operational failure locks outEC use and
  credits0; with cap=M this forces finalCC=M.
- Locked membership and eligibility are different fields. Review rejection or
  numerical failure can preserve screened IDs while disallowing EC use.
- Final model uses all final E+CC and exactly lockedEC. Weights/ESS recomputed
  without changing EC members. EC mean and ESS use same truncatedweights.
  ECshare=min(ESS/(nCC+ESS),1-rho_min), ATE=meanE-hybridmeanC.
- Bootstrap resamples E,CC,EC separately and refits the source model per hybrid
  draw. Repeated rows/IDs remain separate observations. First unavailable draw
  aborts that hybrid attempt and triggers a full new CC-only point/bootstrap
  using its separate stream; there is no valid-draw subset or mixed branch.
- Any final fit/weight failure causes CC-only fallback. CC-only inference
  numerical failure retains the point, missing CI/p and known phi2=0, as S3.1
  prescribes. Ordinary invalid-data/software/review errors propagate.
- Quantile type7, fit epsilon1e-8, MLE maxit100 and Firth maxit200 are explicit
  numerical conventions carried by config/frozen implementation. The manuscript
  says controls are fixed, but does not list their precise values. This is an
  implementation detail to document, not a discovered formula contradiction.
- Outcome-blind synthetic review is a declared DGP harmonization assumption;
  code checks record integrity, not real clinical compatibility. Clinical use
  still needs external protocol review standards; no new cutoff was invented.

## Analytic correction test

`tests/test_manuscript_stage2_inference.R` passed12 checks with handwritten
E/CC outcomes and a private fixed-SE bootstrap double. It checks alpha=.05 and
.10, exact primary CI formula, nominal metadata, one-sided p/decision and the
positive-lower-bound equivalence, explicit90% aliases and unchanged callerRNG.
The test point=.125 and SE=.07 has a positive90% lower bound but negative95%
lower bound, so it detects the original interval mismatch. No fit/draw/trial runs.

## Additional formal-profile checks (parent-authorized test-only work)

`tests/test_manuscript_formal_profile.R` passed42 pure checks. These verify
current/legacy reference profiles and source resolution, the current local
Calibration constructor, formal n_H300 versus legacy n_H230, altered downstream
settings, unknown sources, mixed profiles, H0/H1 source labels, p0/p1 risks,
lambda and prognostic coefficients. Scenario specifications use deterministic
numerical integration only. Tripwires confirm no patient generator, Source PS
fit, bootstrap, reservoir, RNG schedule, trial, or search runs. Caller RNG is
unchanged. The parent corrected the newly detected downstream checks for H0/H1
object/key binding and frozen p0=.45,p1=.60 while retaining the source profile.
The suite also directly accepts complete current and explicit legacy search
configurations through `.production_formal_search_config()`, and rejects changed
M/eta/theta grids, priors, MC/reference targets, shortlist cap, grid scope, mixed
provenance and reduced R/B/B_boot or a validation-sized calibration budget.
These pure configuration guards construct no candidate map or full search.

Only tests/test_prototype_analysis.R assertions were edited (with before snapshot);
its data-generation/fitting/bootstrap test cases were deliberately not executed.
