# Aim 1 interface implementation: one four-method debug replicate

Completed on 2026-11-05. Fixed inputs: nS=68, supplied x=41, M=140, nH=230,
H1, lambda=.50, B=100, B_boot=100. Master seed=2026110581.
Manuscript source: f7494c47be9e8f1caee6365d8affeedfb35d93d6.
M_source=supplied_debug; test_only=TRUE; calibration_status=not_calibrated;
validation_status=not_performed; selected_design=null.

## Executed work

- One independent baseline packet and four method Stage 2 executions.
- One shared planning bank: 100 draws, each containing 140 predictive scores.
- Three hybrid analyses with 100/100 valid hybrid bootstrap draws each;
  one RCT analysis with 100/100 valid CC-only bootstrap draws.
- Matching exercised MLE-to-Firth retry at bootstrap draws 14 and 49;
  both retries succeeded. No hybrid-to-CC-only fallback occurred in this replicate.
- Complete four-method execution elapsed 4.900 seconds, excluding separate tests.
- Stage 1 outcomes, complete two-stage trials, formal simulation,
  formal calibration and formal validation: all zero.
- A separate backward regression replayed ONLY the original 100 planning draws
  on this saved baseline packet and stream. It generated no new patients,
  method Stage 2 execution, outcome or bootstrap draw.

## Saved results

| Method | Planning ESS | Initial CC | Checkpoint | Locked EC | Lock ESS | Final CC | Final EC ESS | ATE | SE | 90% CI | Branch |
|---|---:|---:|---|---:|---:|---:|---:|---:|---:|---|---|
| Support | 102.68971 | 38 | 93: 70E/23CC | 121 | 95.88110 | 45 | 111.65693 | .138594 | .051006 | [.054697, .222490] | hybrid |
| Matching | 60.71486 | 80 | 112: 70E/42CC | 60 | 49.74959 | 91 | 48.66919 | .227036 | .052655 | [.140426, .313646] | hybrid |
| Planning-only | 102.68971 | 38 | not applicable | 121 | 99.08434 | 38 | 113.99975 | .143628 | .057826 | [.048513, .238743] | hybrid |
| RCT | not applicable | 140 | not applicable | 0 | not applicable | 140 | not applicable | .100000 | .059670 | [.001852, .198148] | CC-only |

All methods recruited 140 E. Support and Matching added 7 and 11 CC respectively.
Planning-only did not reassess or top up; its lock ESS is measured after full
recruitment, and its operational ESS is NA. All four phi2 values happened to be 1.
This is not an estimate of power or coverage.

## Checks

- `tests/test_aim1_methods.R`: PASS, shared capture/default regression and
  comparator contracts with mocks/hand-built inputs.
- `tests/test_aim1_interfaces.R`: 50 checks PASS; one mock packet and one mock
  analyzer fault; zero actual patient/prediction/bootstrap executions.
- `independent_design_checks.csv`: 57/57 PASS using saved artifacts and independent arithmetic.
- `independent_record_checks.csv`: 570/570 PASS, including all 102 columns,
  outcome pairing, weighted estimates, saved bootstrap inference and manifests.
- `independent_planning_regression.csv`: 13/13 PASS. Unchanged installed
  tsahec 0.1.0 planner, with no capture_bank argument, matched every saved
  planning value at tolerance 0 (100 draw records, EC IDs, ESS, CC, radius,
  coefficients and standardization). Caller RNG and inputs were preserved.
- All 16 component states are distinct and absent from 48,360 unique states
  in 438 explicitly supplied local historical schedule CSVs. This check does
  not cover unprovided external/server schedules.
- All six method pairs have identical probabilities, uniforms and outcomes
  for their common patient-ID/arm and historical-ID keys.
- The original 40 execution artifacts and historical audits were preserved.

## Scope remaining

The interfaces are repository-source entry points via R/load_aim1.R, not new
exports in the installed package. Stable primary baselines and supplied debug M
are supported. Formal Aim 2 M handoff, shift profile, outer Aim 1 batch/resume,
and formal Tables 3--7 exports remain future work. No package rebuild,
installation or GitHub synchronization was performed in this task.
