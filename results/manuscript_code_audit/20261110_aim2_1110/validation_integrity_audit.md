> Initial module findings and scoped fixes. Final disposition is recorded in docs/code_review/MANUSCRIPT_CODE_AUDIT_1110_ZH.md.

# Aim 2 independent-validation, reporting and execution-integrity audit

Basis: uploaded 1110 PDF and Overleaf `3d0b1ae7003dbf4a1f31d1f49696b991903c23bb` snapshot. Read-only audit of the local tree; no patient generation, trial, bootstrap or formal run. Source line numbers below refer to files before the scoped metadata corrections.

## Main conclusions

The mathematical decision accounting, CP bounds and fixed-rule validation comparisons agree with Sections 4.2, 7.3 and Supplement S2/S3. The n70 user-facing defaults alone do not establish an executable n70 formal handoff: the existing production qualifier still binds the archived n68 profile. Existing formal qualification checks must be updated coherently for new tasks, while archived plans retain their identities.

### Confirmed gaps

1. **P1: old formal profile blocks the current manuscript.** `R/simulation/production_runtime.R:90-100` checks `design_reference_parameters()` and manuscript commit `3862145`; the referenced profile is n68/28/45, prior C(9,11), old threshold/sample-size grid. Current Sections 7.1/7.3 specify n70/20/50, nH300, C(4.5,5.5), M101:200 and 40 threshold pairs. Formal validation accepts only evidence produced under the production gate, so its current capability is legacy-profile capability. Root owns this correction.

2. **P2: generic summary and status files mislabel formal tasks as debug.** `R/simulation/simulation_summary.R:209-220` always emits `test_only=TRUE`, `calibration_status=not_calibrated`, `validation_status=not_performed` and a pilot-only interpretation. Formal `_assess_independent_validation()` calls this summarizer and `_independent_validation_outputs()` writes those groups directly. `R/simulation/simulation_replicates.R:688-689` likewise writes permanent pilot flags to `run_status.json`, even for a sealed formal batch. Numeric counts are unaffected; output provenance conflicts with the actual outer context. Safe correction: derive summary phase/test flags and run-status qualification from the actual records/batch; retain debug flags and leave acceptance authority with the outer evidence/classification controller.

3. **P2: user-facing execution counter omits failed trials.** `R/simulation/aim2_validation_user.R:227-228` counts only completed rows, whereas formal `_assess_independent_validation()` at `R/validation/validation_production.R:315-318` counts completed+failed as formal executions. An analysis/software error after a trial starts would therefore produce an understated user-facing execution count. Safe correction: count attempted requested tasks (`completed` or `failed`) separately from completed count, preserving no-rule counts zero. No scientific rule changes are required.

4. **P2 reporting guard gap: Table 8 trusts a supplied classification after checking IDs/counts.** `R/reporting/table8_export.R:16-49` validates run IDs, count equality and completion, but never recomputes the CP comparisons. A classification relabeled passing with unchanged IDs/counts would be accepted even for R5 H0=0/H1=4, whose arithmetic is inconclusive. This does not mean producer output is wrong; it is a gap in the independent exporter contract. A pure recheck using the standard .05/.80 and .95 CP conventions can reject inconsistent classification. Parent may choose whether to implement in this scope.

5. **Source drift is material to audit/reuse.** Local final_analysis, complete-trial record schema, batch schema and summary contain CI-level metadata differences from GitHub; local analysis uses fixed 95% CI while Section 6.3 and Table 6 specify `100(1-2 alpha_star)%` (90% at .05). Stage2-audit agent owns detailed method findings. Do not silently attach an old audit to current sources or re-sign a historical bundle.

## Function-to-manuscript inventory

| Function / file | Purpose and input | Output / manuscript alignment |
|---|---|---|
| `check_validation_readiness`, validation_frozen.R:76 | Selection, original calibration evidence and matching frozen bundle | Recomputes producer/adapter winner; no winner stops before RNG/data. Section4.2/S2 step5. |
| `.validate_frozen_calibrated_bundle`, validation_production.R:7 | Frozen map, design, scenarios, implementation and sources | Enforces map/config/manuscript identity, inherited B/B_boot and evaluated implementation. S2 freeze. |
| `make_independent_validation_plan`, validation_production.R:62 | Qualified evidence/bundle, explicit R, seed, ID/output and prior registry | Validates readiness/budget first, then independent components and new reservoirs. R5000/B1000/boot1000. S2 step5. |
| `.validate_independent_validation_plan`, validation_production.R:146 | Sealed plan | Rechecks scenario/map/analysis budgets, stream schedule, original calibration states, reservoirs, requested task coverage, source/runtime and batch binding. S2 independence/freeze. |
| `run_independent_validation`, validation_entry.R:9 | Original selection/evidence, bundle and explicit plan | Rechecks readiness and dispatches only qualified formal tasks. No fixture or public override. |
| `.run_validation_dispatch`, validation_production.R:349 | Validated plan plus exact output path/resume | Saves original plan/evidence/streams, uses existing trial batch; records partial output and rethrows software errors. S3.1. |
| `.assess_independent_validation`, validation_production.R:286 | All requested records matching sealed tasks, complete flag | Recomputes H0/H1 counts and CP endpoints; passing if U0<=.05 & L1>=.80; failing if L0>.05 or U1<.80; otherwise inconclusive; incomplete execution takes precedence. S2 step5. |
| `classify_validation_counts`, validation_assessment.R:24 | r,u,R for H0/H1; c0=.05,c1=.80,confidence=.95 | Pure arithmetic. One-sided97.5% endpoints use r for L, r+u for U. At least95% joint acceptance-bound coverage. Correct. |
| `classify_validation_records`, validation_assessment.R:65 | Dedicated fixture records with full scenario/replicate IDs | Debug-only arithmetic and summary; cannot issue formal certificate. Correct separation. |
| `aim2_validation_config`, aim2_validation_user.R:30 | Frozen object/RDS, evidence object/RDS, R, independent seed, output/registry | Flat six-field inputs; no B/B_boot override. Correct inherited implementation. |
| `prepare_aim2_validation`, aim2_validation_user.R:140 | User config | Readiness before stream allocation; missing winner saves typed empty summary/true JSON null then raises named condition. Correct. |
| `run_aim2_validation`, aim2_validation_user.R:235 | Saved user plan, resume | Rechecks sources/runtime/input/registry then formal dispatcher. No rule selection. Correct, subject to old production-profile blocker. |
| `.aim2_validation_user_plan`, aim2_validation_user.R:180 | Existing user plan | Source/input/registry membership and path binding; rejects changed source or input instead of silently resuming. Correct. |
| `.aim2_validation_output`, aim2_validation_user.R:214 | Saved plan/raw result | Separate fixture/formal labels and summaries; execution-counter issue above. |
| `make_aim2_validation_fixture`, aim2_validation_user.R:248 | Explicit original calibration plan and candidate ID | Unselected test-only fixture; never selects first/ranking winner. Correct engineering-only role. |
| `validate_local_validation_fixture`, validation_user_fixture.R:239 | Sealed explicit fixture | Reopens original immutable plan/search/streams and matches relative engine hashes. Cannot become formal; no old provenance re-stamping. Correct. |
| `prepare_trial_batch`, simulation_replicates.R:113 | Exact map/scenarios/profiles/context/streams | Every requested task retained, explicit formal context required, injected runner restricted to marked unit tests. Correct. |
| `run_trial_batch`, simulation_replicates.R:429 | Sealed batch + output/resume | Durable one-task checkpoints, adopt orphan checkpoint without rerun, preserve original streams, failure snapshots and stop. Correct engineering behavior. |
| `summarize_trial_records`, simulation_summary.R:126 | All requested rows, grouped phase/scenario/profile/rule | Counts each trial once; early and ATE paths mutually exclusive; point/MCSE NA if unresolved; bounds[r/R,(r+u)/R]; full-enrollment mean only if evaluable all R. Numeric accounting correct; fixed debug labels need correction. |
| `export_table8`, table8_export.R:55 | Saved records, new output, original classification | Recruitment reference nS+2M only for initiated Stage2, otherwise nS; incomplete recruitment remains missing and prevents full mean savings. Correct reference/missingness. Classification consistency gap above. |
| `replay_complete_trial`, simulation_replay.R:99 | Saved random debug result and original component states | Same-sample replay only; formal provenance refused; source mismatch rejected and old unbound source explicitly labeled. Correct, not new independent replicate. |
| `summarize_pilot_runtime`, simulation_runtime.R:7 | Saved task-stage timings + all requested rows | Requested/measured/failed timing counts, actual elapsed summaries. General descriptive arithmetic, no scientific inference. |

## Checks verified statically

- CP lower endpoint uses `qbeta(.025,r,R-r+1)` and upper uses `qbeta(.975,r+u+1,R-r-u)`, with0/1 boundary conventions, matching S2.
- All requested trials, including Stage1 stops, M=0 and failed/pending tasks, remain in program-decision denominators. Early-stop phi2 is NA while phi_pos is known, so not-run Stage2 is not counted unresolved.
- No analytic Stage1 probability is added again to direct complete-trial proportions.
- Unknown decisions suppress point probability/MCSE; terminal prescribed CC-only inference failure is known phi2=0 and differs from software execution failure.
- Formal validation reuses a frozen rule, does not search/rank candidates, and forbids extra R/seed changes via sealed signatures.
- B and B_boot cannot be replaced by validation user input; frozen implementation and source hashes are rechecked.
- Validation schedule has a new phase/substream namespace, excludes original calibration states and supplied earlier reservations; new reservoirs are generated only after genuine handoff.
- Current user entry registry scans all relevant saved result schedules plus explicitly supplied registry; core historical auto-registry only names earlier batch roots. Preserve explicit complete registry handling.
- JSON null uses explicit `jsonlite::write_json(...,null="null")` in user/production evidence writers; no winner is not substituted by a fixture.

## Cleanup recommendation

Keep original immutable historical plans/audits/fixture implementation where compatibility requires them. Remove outdated example paths from primary user navigation or move them to development/history with an explicit compatibility pointer. The canonical local primary entry should expose only calibration and validation, with code-map links to the shared engine. Do not delete source modules solely because their comments say debug: several are reused by formally qualified execution contracts.

## Implemented scoped metadata correction

At root authorization, corrected only the shared summary/status qualification labels in
`R/simulation/simulation_summary.R` and `R/simulation/simulation_replicates.R`.
Before copies were preserved under the new audit's `before/` tree.

- Legacy workflow records without a `test_only` column remain test-only. Formal
  phase summaries require explicit FALSE, and debug/formal phase/flag conflicts stop.
- Descriptive formal-validation summaries retain `test_only=FALSE`, calibrated
  input status, and `validation_status=pending_assessment` after attempted tasks.
  This metadata never grants passing/admissible status. Formal-calibration
  summaries remain not_calibrated until the evidence-selection controller acts.
- `write_trial_batch_tables()` derives its status from the actual outer batch,
  cross-checks row flags, and does not rewrite preserved kernel records.
- New pure test `tests/test_reporting_qualification.R`: **26 checks passed**.
- Existing pure summary tests: **53 passed**; validation-count/record arithmetic:
  **52 passed**; saved ten-record Table8 regression passed.
- Tests create no random trial, patient, bootstrap, formal calibration or formal
  validation data. No production readiness rule was relaxed.

The execution-counter and Table8 reclassification findings were reported to root
and were not changed by this subtask.

## Implemented Table8 classification consistency guard

At subsequent root authorization, `R/reporting/table8_export.R` now independently
recomputes the original CP/joint classification from the raw summarized requested
counts, using explicit `stats::binom.test(...,conf.level=.95)` endpoints, the
fixed .05/.80 inequalities and the supplied explicit execution-complete flag.
The same r/u/R uncertainty convention is retained. Inconsistent supplied labels
are rejected even when IDs and count declarations still match.

The exporter still accepts debug records with classification=NULL as
not_performed; no evidence gate, statistical method, threshold or label was
added. Historical ten-row savings remain19.2/85.0. Extended pure tests cover
asserted passing/failing for the R5 inconclusive example, valid synthetic
passing/failing counts, incomplete execution, missing execution flag and
contradictory incomplete labels. Before copies and the final test log are in
the new audit. No new trial, patient, bootstrap or formal run was executed.

## Final formal-entry integration and engineering scaling review

Read-only final pass; no profiling, new data or formal execution.

### Concrete new user-entry source-coverage blocker

At the inspected version, `R/simulation/aim2_calibration_user.R:96-99` uses
`tsah_source_files("calibration")` even for `debug=FALSE`. Formal
`prepare_hybrid_calibration()` calls `.production_require_source_coverage()`
(`R/calibration/calibration_production.R:27-30`), whose required inventory is
`tsah_source_files("production")` (`production_runtime.R:122-129`). The calibration
inventory omits `R/load_validation.R` and `R/validation/validation_production.R`.
Thus the new formal user route would stop at source coverage after preparation.
Minimal correction is production source scope for formal mode and unchanged
calibration scope for debug mode; this was reported to root. No additional
statistical or qualification relaxation is required.

### Engineering scaling concern, not a statistical-method finding

`R/calibration/calibration_production.R:38-41,62-67` prepares 2*R shared reservoirs
and puts the full bank, all streams and schedule into each candidate's production
context. For the formal budget, each context therefore includes 4,000 reservoirs.
Although `run_trial_batch()` copies a compact context into each run_spec, line528
still calls `.simulation_signature(batch$production_context)` inside the
per-requested-trial loop (lines498-531). The signature helper in
`R/simulation/simulation_data.R:31-35` serializes its entire input to a raw vector,
writes that raw vector to a temporary file and hashes the file.

Consequently one 4,000-trial candidate performs about4,000 full-bank signature
serializations; across up to3 candidates this repeats for each candidate. With
a bank growing with R, this is an O(R^2) serialization/write overhead term.
The actual constant, byte volume and wall time have not been measured here.
The per-trial `started <- proc.time()` is assigned only after this signature
(line533), so `trial_total` stage timing excludes this full-bank hash cost even
though actual batch wall time includes it. The compact run_spec/checkpoint does
not itself store the complete bank, so the specific concern is repeated
serialization/I/O, rather than a demonstrated duplicate-bank checkpoint leak.

Batch/search integrity validators additionally hash full sealed payloads and
validate each reservoir during preparation or run/resume; those are less frequent
whole-task checks. Per-trial context validation then checks current source files
again (`production_runtime.R:174-175`) and validates the selected single reservoir.
No statistical failure or independence error follows from this overhead, but
full-R production runtime/resource readiness is not established by R5 workflow
checks. Future engineering work could bind a once-validated context signature
outside the trial loop while retaining all source/plan/context checks. This final
audit does not implement or certify such optimization.

## Minimal immutable-context cache implemented

At root authorization, `run_trial_batch()` now computes its validated immutable
production-context signature once per invocation, outside the requested-trial
loop. Each compact run_spec receives the identical original full-context hash.
`_validate_handoff_records()` computes that full signature once per candidate
with completed records, then compares every completed row against the cached
value. No checkpoint schema, reservoir, stream, scientific record, qualification
rule or stored context signature format was changed.

`tests/test_context_signature_cache.R` passed **11 pure checks**: private marked
unit dispatch observes exactly one full-context hash for fixture counts1 and6,
all resulting values equal the original uncached hash, completed resume does
not dispatch fixtures again, and handoff verification uses exactly2 hashes for
two candidates with4 versus24 constructed records. An altered row hash still
fails. Caller RNG is identical. These are synthetic contract fixtures, not
patient/trial/Monte Carlo executions. The final log is saved in the new audit.

### Remaining checkpoint I/O concern (reported only)

`_batch4_manifest_save()` (`simulation_replicates.R:402-407`, before this edit)
rewrites the manifest RDS, all requested record rows, accumulated stage timings
and JSON attempt/hash metadata. The runner invokes this when reserving each
attempt and after each completed task, with additional run-start/final writes.
Thus cumulative manifest/table write volume can still grow quadratically with
R even though per-task checkpoints are compact and their schemas are unchanged.
The full reservoir bank is saved with the batch/search specification, not inside
every compact per-trial checkpoint. Actual I/O byte volume and runtime were not
profiled, and the audit does not redesign this storage mechanism or claim formal
resource readiness from the small contract tests.
