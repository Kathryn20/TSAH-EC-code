# Aim 1 RCC preparation: local engineering checks only

This delivery adds one configuration, one 80-slot array and one collector for
n_S=70, supplied x=42, n_H=300 and expected M(42)=155. It reuses the accepted
b5ae76e package and the saved R4000 prospective Validation amendment. No package
was rebuilt, no remote system accessed, and no Aim 2 input or existing audit changed.

## Planned execution, not an executed simulation

- Slots 1–60: high/moderate/low overlap × H0/H1, 10 batches per cell.
- Slots 61–80: moderate mild baseline shift × H0/H1, 10 batches per cell.
- Each batch has 200 packets. Every primary packet pairs four methods;
  each shifted packet pairs Support and Planning-only.
- R=2000 per setting/scenario; B=B_boot=1000. Total: 16,000 packets, 56,000 method executions.
- Primary seed is explicitly supplied by the user; shift seed is primary seed+1.
  Both full plans are prepared once. Actual component states are checked against
  the genuine calibration/validation states, its preserved prior RNG registry,
  additional user schedules, and the other Aim 1 plan.
- The illustrative seed in preview_configuration.json was used only for a pure
  configuration preview; it reserves no streams and authorizes no run.

## Qualification and R4000 compatibility

The public prepare entry first requires completed passing formal validation.
It then loads the exact original budget_amendment.R/.rds and uses the original
full handoff authority, including raw-record/checkpoint checks and MC reassessment.
M=155 is only an expectation: it must equal the positive validated M(42).
The original package and R5000 public budget remain unchanged. The new engine is private.

Full authority is checked once per worker/resume process. Immutable cached receipt
inputs are monitored for filesystem drift, and source/prior fingerprints are cached
only while unchanged. This avoids repeated scans of all 8,000 validation checkpoints
for every packet. New/resumed workers and the collector perform the full authority
check again. No public fixture/override bypass was added.

The currently running real validation was not inspected. Genuine R4000-to-Aim1
end-to-end handoff remains pending that validation's completed passing result.
Local synthetic typed-contract success is not evidence of a real passing validation.

## Persistence and resume

Each successful packet saves one signed completion.rds containing scalar method
records, assigned component states, identity digests and timing. It does not retain
all successful fits or bootstrap indices. Scientific calls and their order reuse
existing functions; numerical rules, Firth retry and whole-analysis fallback are unchanged.
Errors save complete available context in failure.rds and stop without assigning
statistical non-rejection. A same-task resume verifies and skips completed packets,
preserves interrupted directories, and rejects changed sources/configuration or saved errors.
Batch workers write only their own progress and use execution locks.

The collector retains all 16,000 requested tasks and refuses final export when incomplete.
Complete results use the existing export_aim1_tables() arithmetic. Repeated completed
collection verifies saved outputs rather than rerunning packets or rewriting tables.

## Actual checks

- 20 controller checks passed:80-slot partitioning, fixed budgets, missing validation
pre-RNG stop, saved-result light-pipeline equivalence, error context, duplicate/missing
assignment and source/configuration drift,199 completed + 1 interrupted resume, completed
skip, incomplete denominator retention and complete/idempotent collection.
- The light-pipeline test reused four saved method-result objects and the original
record translator. It did not generate data, fit models or draw bootstrap samples.
- The complete export fixture contains 56,000 deterministic cloned test-only rows.
Table 3–7 cell counts are 12, 18, 20, 20, 8; all compact unit_tables remain test_only=TRUE.
They are engineering fixtures, not simulation results or manuscript estimates.
- Actual R4000 amendment contract checks, rejection of forged passing fields,
namespace/body preservation, registry discovery/union and cache-drift checks passed.
- Root RNG state remained unchanged. Shell templates and examples passed bash -n.
- Frozen deployment 177 files and the 329 previously published debug files retain their hashes.

Actual new patients/outcomes/Monte Carlo trials/bootstrap draws/formal Aim1 plans/
Slurm submissions: 0. See implementation_status.json and individual test logs.
The delivery has not been uploaded or synchronized to GitHub in this task.

## Files

Read docs/code_usage/AIM1_RCC_EN.md in source_snapshot for the English user manual.
changes.csv lists twelve added source/test/doc files; SOURCE_SHA256SUMS fingerprints
the live checkout files. source_snapshot preserves the final tested versions.
Existing package/audit test dependencies are fingerprinted in test_dependencies.csv.
SHA256SUMS seals this audit. No historical audit was overwritten.
