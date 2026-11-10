# Single complete-trial debug audit

Path: stage2_completed; run_status: completed; decision_status: known.
Stage 1: n_s=70, x=46; selected M=155; total new enrollment=279.

This is one complete-trial debug record, not calibration, validation, power or coverage evidence.
Stage 1 X/Y/response probabilities and all completed stage data are saved exactly as supplied.
The writer does not generate outcomes, repair missing values, select targets or change decisions.
Unit-test fixtures, when present, are labeled in run_spec/record; they are not generative-trial evidence.
Not-run Stage 2 inference and ESS remain NA/null; absent stage files are listed in stage_status.json.
Counts of zero actual enrollment do not imply measured zero ESS.

Read record.json and stage_status.json first. replicate.rds is the exact replay snapshot.
target_rule.rds retains the entire planning mapping and traces, not a calibration certificate.
rng_streams.json, settings and source checksums support same-sample replay.
audit_events.json preserves ordered decisions, review provenance and numerical recovery.
A known no-positive decision with no valid inference is not a valid non-rejection.
Execution errors are saved separately and are never assigned a statistical outcome here.
artifact_manifest.csv is generated last and intentionally excludes itself.
