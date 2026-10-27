# Batch 12 independent deterministic verification

The final saved preflight passed **3,238 checks** in 1.132 seconds. The verifier did not source design/calibration loaders or construct patient data, prediction cohorts, bootstrap resamples, or trials. Its entire R RNG state remained unchanged.

- Verified all 60 threshold pairs, 59 distinct complete mappings, all 16 continuation paths, M=0/status rules, 58,560 saved trace cells, complete aliases, and first-pair representatives.
- Recomputed 70 selected PreP values using an alternative beta-binomial identity for posterior superiority, without repeating the full PoP grid.
- Independently enumerated the Binomial reference probabilities, feasibility bounds, expected enrollment, and complete shortlist ranking.
- Checked all 2,001 CP rows and independently inverted Binomial tails at the acceptance boundaries. For R=2,000, null positives plus unresolved must be at most 80; alternative positives must be at least 1,636.
- Verified all 44,000 deterministic component-state transitions and disjointness from 1,884 historical states across 19 batch 4–11 ledgers. The reserved states are shared across candidate comparisons and have not been consumed by scientific execution.
- Verified 66 current source fingerprints, all final payload checksums, unchanged historical reference source label, zero forbidden-call attempts, real JSON null for the winner, and all 12,000 tasks marked reserved/not started.

The final reference shortlist, in order, is:

1. `candidate-d41571aa845b9bc1`
2. `candidate-14fda275016c3fbd`
3. `candidate-f13917f6fc9d8930`

These are reference-screen candidates. No hybrid winner exists. `launch_authorized=false`, and resource readiness is `not_ready`: formal peak memory, full storage allocation, and full-context hashing cost remain unmeasured.

The first two pre-delivery technical attempts are preserved separately. Findings and their resolutions are retained in `independent_finding_001.json` through `003.json` and `independent_resolution.json`; the final checks do not retroactively relabel failed attempts.

Command:

```sh
/opt/homebrew/bin/Rscript results/batch12_verification/independent_preflight_audit.R results/batch12_preflight/20261027_batch12 results/batch12_verification/20261027_batch12
```

Formal calibration and independent validation executions remain zero.
