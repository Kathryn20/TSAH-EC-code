# Fixed-input debugging audit

Inputs: n_S=49, x=30, M=52, scenario=H1, seed=20261026.

Debug controls: B=50, B_boot=100. No outer replicate loop was run.
This packet does not estimate q_j, Type I error, power, bias or coverage.
Stage 1 baselines were unconditional and x was supplied separately.
Outcomes were generated only after outcome-blind recruitment and EC lock.

Read summary.json first; audit_events.json contains ordered decisions/fits.
replicate.rds retains all stage snapshots, model objects and bootstrap indices.
rng_streams.json and source_checksums.csv support same-data/same-code replay.
Use R/load_fixed_input_prototype.R before readRDS() to inspect the packet.
No-valid-inference is a known no-positive decision, not a valid non-rejection.
Execution errors stop and save a separate recovery snapshot; they are not outcomes.
