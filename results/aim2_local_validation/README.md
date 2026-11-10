# Local Validation entry verification

The primary entry received the existing local Calibration output with no
qualified winner. It stopped before RNG allocation or patient generation and
saved readiness and zero-execution results. An explicit workflow fixture was
then frozen from candidate-c38c81ddcca7dbff in the unchanged original
Calibration artifacts. It is unselected, uncalibrated and test-only.

The fixture inherits n_S=70, gates 20/50, n_H=300, the complete M(x),
B=20 and B_boot=30. Neither debug round performs selection or changes the rule.
Its original statistical engine hashes are verified against current files by
canonical relative path. Old provenance is retained verbatim.

| Round | Role | Independent seed | H0 trials | H1 trials | Formal validation |
|---|---|---:|---:|---:|---:|
| 20261110_local01 | Initial interface workflow check | 2026111029 | 5 | 5 | 0 |
| 20261110_local02 | Final-source regression after relative-path correction | 2026111031 | 5 | 5 | 0 |

The total is 20 new fixture complete trials and zero new Calibration trials.
Formal Calibration and Independent Validation execution counts are both zero.
Each round stopped deliberately after one saved checkpoint, resumed the other
nine and then skipped all completed tasks. Every task attempt count is one.
Each round has 110 distinct component states, excludes original Calibration
states, and uses new historical/trial baseline reservoirs. Caller RNG is unchanged.
Both debug classifications are inconclusive. Formal classification remains
not_performed, including the fixture Table 8 exports.

The first complete check took 8.452 seconds. The final-source check took
8.208 seconds on this development machine. These are workflow measurements.
They do not establish formal operating characteristics.

Read each round's fixture_workflow/validation_output.rds,
validation_summary.csv and validation_status.json. no_qualified_rule/ and
fixture_refused_by_primary/ record the stopped primary calls. Source snapshots,
all requested records, RNG schedules, checkpoints, representative full trial
audits and preserved error evidence are included.

Tests passed with 130 primary entry checks, 34 fixture-contract checks,
52 pure validation-classification checks and 80 local Calibration compatibility
checks. Private synthetic dispatch tests create no executable formal plan.
An empty registry and evidence paths relative to the caller working directory
were checked independently. The archived original validators were preserved.
