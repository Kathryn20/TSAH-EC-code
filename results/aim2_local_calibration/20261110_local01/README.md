# Local Calibration workflow debug

The finite example uses n_S=70, gates 20/50, n_H=300, lambda=.50,
experimental Beta(1,1), control Beta(4.5,5.5), eta=.91, theta_U=.50,
and the fixed candidate grid 155:162. It has one reference-shortlisted mapping.
Each H0/H1 scenario has R=5 complete trials, B=20 and B_boot=30.
The prespecified seed is 2026111017.

| Scenario | Completed | Stage 2 entered | Early positive | ATE positive | pi+ | MC lower | MC upper | Mean new enrollment |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| H0 | 5 | 1 | 0 | 0 | 0 | 0 | 0.521824 | 114.0 |
| H1 | 5 | 4 | 0 | 3 | .60 | .146633 | .947255 | 215.2 |

The test stopped deliberately after the first durable checkpoint, resumed the
remaining nine tasks, then resumed the completed task once more. All ten task
attempt counts remain one and completed checkpoint bytes match.
All 110 component states are distinct. Caller RNG is preserved.
Preparation took 3.644 seconds. The resumed execution took 4.415 seconds.
The complete scripted check took 10.992 seconds on this development machine.

The saved status is no_admissible_design under this debug budget, with a null
selected ID, mapping and frozen design. Every result is test_only and
not_calibrated. No formal calibration or independent validation was executed.
The small run checks workflow execution and supplies no formal operating
characteristic conclusion.

Read calibration_output.rds, calibration_summary.csv and calibration_status.json
first. The workflow folder retains all requested trial records, component
streams, checkpoints, partial-error evidence and representative trial audits.
source_snapshot records the exact evaluated implementation. The absolute source
paths in plans identify the isolated checkout used for this check.
verification.txt records the unit and compatibility checks.
Reproduction uses development/debug/run_aim2_local_calibration_debug.R from a
source project root and requires a new output directory.
