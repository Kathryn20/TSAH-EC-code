> Initial module findings and scoped fixes. Final disposition is recorded in docs/code_review/MANUSCRIPT_CODE_AUDIT_1110_ZH.md.

# D1/D2 and Calibration manuscript audit

Basis: Overleaf `3d0b1ae7003dbf4a1f31d1f49696b991903c23bb`, Sections 3, 4.1/4.2, 7.3, Supplement S1/S2; supplied 1110 PDF extracted text. Local files were inspected with current GitHub main as a comparison. No trial, bootstrap or full 40-pair search was run.

## Function inventory and scientific correspondence

| Functions | Purpose / inputs / output | Manuscript | Finding |
|---|---|---|---|
| `validate_stage1_rule`, `stage1_gate` | Explicit nS/bounds/x -> futility, continuation, early positive | 3 | Boundary inclusions correct: x<=20, 21:49, x>=50 |
| `check_count`, `check_probability`, `check_prior` | Validate scalar counts/probabilities/prior shapes | 4.1 | Ordinary errors for invalid input; no statistical-failure conversion |
| `beta_binomial_mass` | m,a,b -> predictive PMF | 4.1/S1 | lchoose+lbeta expression correct; mass/finite check present |
| `posterior_superiority` | Four independent Beta shapes -> Pr(E>C) | 4.1 | Finite beta sum for integer aE; integration otherwise; noninteger control shapes supported |
| `predictive_probability` | nS,x,m,priors,eta -> PreP | 4.1 | E posterior uses Stage1 x, control uses prior only; future samples independent; PoP>=eta correct |
| `select_target_size`, `build_target_map` | Fixed candidate sizes/thresholds -> minimum M(x) or 0 and all traces | 4.2 | Minimum/zero/status formulas correct; raw historical API retains optional expansion (see below) |
| `.target_planning_config`, `build_design_target_map` | Canonical planning config -> nonexpanding full map | 4.2/7.3 | Wrapper forbids M_cap differing from grid max; correct |
| `.validate_target_map_payload` | Full map plus traces -> internally checked canonical data | 4.2 | Every continuation count/grid row, minimum selection and zero classification checked |
| `freeze_target_map`, `validate_frozen_target_map`, `query_target_size` | Full uncalibrated map, source commit, realized x -> sealed lookup | 4.2 | Planning integrity lock clearly separate from calibrated-design qualification; M=0 retained |
| `.calibration_search_config` | Explicit search -> canonical grid/criteria | 7.3/S2 | 40-pair current outer defaults pass through; direct lower contract does not infer current profile |
| `prepare_calibration_candidates` | Search -> complete maps, aliases, dedup, reference shortlist | 4.2/S2 steps 1-2 | Lexicographic eta/theta representative; full M vectors including zeros determine dedup |
| `check_calibration_feasibility` | Frozen map/H0/H1 -> early-null and maximum-H1 bounds | S2 step 2 | Correct exact probabilities, zero paths counted nonpositive |
| `exact_reference_probability` | m,pE,pC,alpha -> q-tilde | S2 step 2 | Independent Binomial counts; unpooled variance; strict Z>critical; denominator-zero signs correct |
| `rank_reference_candidates`, `screen_calibration_mappings` | Feasible maps -> at most 3 reference candidates | 7.3/S2 step 2 | Reference .10/.80, nS+2 sum b(x)M, full tie order, unrounded values correct |
| `validate_calibration_preparation` | Saved preparation -> complete-search contract | S2 steps 1-2 | Previously checked row count rather than Cartesian coverage; corrected in this audit |
| `cp_program_bounds` | r,u,R -> conservative CP bounds | S2 step 4 | L uses r, U uses r+u, .025 tails = one-sided97.5%; point missing when u>0 |
| `assess_hybrid_candidates`, `select_hybrid_rule` | All requested records + map metadata -> MC admissibility and ranking | S2 step 4 | U0<=.05/L1>=.80; H1 enrollment, -r1/R, maxM, meanM including0, eta,theta order correct |
| `aim2_calibration_config`, input/review/prepare/run/read helpers | User inputs -> current local_debug workflow and outputs | 7.1/7.3/S2 | Defaults n70/20/50/nH300, priors1,1 and4.5,5.5, M101:200 and eta10/theta4 correct; entry intentionally debug only |
| `prepare_hybrid_calibration`, `run_hybrid_calibration` | Full frozen preparation/scenarios/budget -> production records/evidence | S2 steps3-4 | Statistical reuse correct; current formal-profile gate still historical, so n70 cannot reach this path before repair |
| `.validate_handoff_records`, `make_calibration_evidence`, `adapt_calibration_evidence`, `freeze_calibration_winner` | All sealed requested rows -> recomputed evidence/winner or NULL | S2 steps4-5 | Recomputes counts, enrollment, MC bounds, ranking; raw record completeness and runtime binding good |
| `evaluate_target_map` | Caller supplied conditional q0/q1 -> point-probability sums | 4.2 | Algebra correct and q(x,0)=0 enforced; explicitly noncertifying caller-provenance API, not formal calibration |

## Confirmed issues and minimal repairs

### P1: production profile cannot accept the current manuscript

Before review: `R/simulation/production_runtime.R:90-100` obtains the old `design_reference_parameters()` and hardcodes manuscript3862145; `R/design/design_reference.R:10-26` contains n68, bounds28/45, prior9/11, M140:200, theta.35:.60; `production_runtime.R:126` requires nH230. Current manuscript requires n70, gates20/50, prior4.5/5.5, nH300, M101:200, eta.90:.99, theta.50/.60/.70/.80. The local debug config alone does not enable matching formal producer/evidence qualification. Root owns repair.

### P2: complete pair coverage and alias-to-trace binding

Before review `calibration_contract.R:230-253` verified counts, pair list names and equal M vectors, but did not verify the declared Cartesian grid occurs exactly once, nor each stored pair trace's thresholds against its alias row. Identical M vectors allow omission/duplication or relabelling without changing counts. Implemented deterministic expected-pair check and full trace/config binding; it does not recompute PreP or consume RNG. Added focused resealed-artifact tests.

### P2: formal empty-shortlist status loses its distinction

`calibration_handoff.R:130-132` overwrites the core's `no_candidate_advanced` to `no_admissible_design` for every completed search with no winner. S2 distinguishes an empty reference shortlist from no admissible hybrid rule after evaluation. Local wrapper restores its own label, but formal producer does not. Preserve no_candidate_advanced for empty-shortlist output (root notified).

### P2/current-facing legacy surface

`user/simulation_aim2.R` and `R/simulation/aim2_user_runtime.R` remain installed-package legacy workflow, root README still points there, and script controller has old priors/commits/scenario defaults. `user/aim2_reference.R` is a historical lower-floor scan using100:200/two theta values and strict5%/.80 reference targets, unlike current fixed101:200/40pair/.10 reference screen. Archive/demote these user surfaces rather than keep multiple incompatible 'current' entry paths. Keep historical frozen source/audit bytes.

### Lower-priority direct API caveat

`planning_helpers.R:107-151` and `target_size_planning.R:12-28` still accept M_cap larger than max(candidates) and can expand a raw exploratory search. Current design/calibration wrappers prevent this and frozen-map validator rejects expanded traces. Either clearly retain as legacy exploratory helpers or remove expansion in the maintained interface with compatibility decision; it is not an observed current pipeline statistical error.

### Incomplete search specification validation

Lower `.calibration_search_config` validates p0 and p1 individually but not p1>p0; the current local user input layer does reject p1<=p0. Adding the relation at shared contract level would strengthen direct API input safety without changing current inputs. No scientific default is needed.

## Implemented scoped change and checks

Changed only `R/calibration/calibration_contract.R`; added `tests/test_calibration_grid_coverage.R`. Before snapshot saved under the audit `before/` tree. New test: 12 checks passed, tiny one-size four-pair exact planning only, zero random trials. Existing candidate compatibility:46 checks passed; selection arithmetic:48 checks passed. Existing local Calibration compatibility:82 checks passed. Logs in `results/manuscript_code_audit/20261110_aim2_1110/`.
