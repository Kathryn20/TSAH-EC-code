# Batch 12: formal hybrid-calibration preflight only

Basis: Overleaf `6a31e0df97c5bf29b22afaf8`, commit
`386214537f8dac33967dbc7576053ab533f0e262`, Sections 3–6 and Supplements S2/S3.
The remote commit and clean local manuscript checkout were checked on 2026-10-27.
The manuscript and historical design engine were not edited.

## Frozen search and implementation

| Item | Frozen specification |
|---|---|
| Main method | Working six-main-effect Source PS, existing MLE/Firth retry, original Normal prediction |
| Stage 1 | nS=68; futility x≤28; early positive x≥45; continuation x=29,…,44 |
| Planning priors | Experimental Beta(1,1); control Beta(9,11) |
| Complete grids | eta=0.90,…,0.99 by0.01; thetaU=0.35,…,0.60 by0.05; M=140,…,200 by1; thetaL=0.10 |
| Search size | 60 threshold pairs; all16 continuation paths and every M=0 retained |
| Reference screen | Exact independent Stage2 Binomial Wald enumeration; pi-tilde0≤0.10 and pi-tilde1≥0.80; at most3 mappings |
| Formal numeric budget | R=2000 per mapping per H0/H1; B=B_boot=1000 |
| Reference scenarios | nH=230, lambda=0.5; H0 pE=pC=0.45; H1 pE=0.60,pC=0.45; existing six-covariate primary DGP |
| Downstream rules | kappa=0.5,rho_min=0.1,xi=0.5,alpha_star=0.05,CC cap=M; unchanged recruitment/checkpoint/review/lock/top-up/ATE/bootstrap/fallback |
| Execution profile | Current local host; serial;1 worker; no scheduler/cloud submission |

Source fingerprints bind the entire downstream implementation, numerical controls,
review assumptions and fallback, as well as the preflight code. The old
`design_reference_parameters()` source label `df9e585` is preserved; its numeric
fields are checked against the current manuscript rather than relabelled.
BB remains a sensitivity method and empirical a benchmark; neither enters this
primary calibration search. No oracle method is loaded into the final estimator.

## Deterministic shortlist, not a selected design

Full-vector deduplication yields59 unique mappings. All aliases,61 M-grid values
per path, minimum-M traces, feasibility bounds and reference enumeration are saved.
The three reference-ranked candidates are:

| Rank | Candidate | eta | thetaU | M(29:34) | M(35) | M(36:44) | Reference pi0+ | Reference pi1+ | Reference expected enrollment |
|---|---|---:|---:|---|---:|---:|---:|---:|---:|
|1|candidate-d41571aa845b9bc1|0.93|0.45|all0|140|140|0.00927418|0.80144314|280.59118|
|2|candidate-14fda275016c3fbd|0.94|0.45|all0|143|140|0.00937539|0.80184320|280.80154|
|3|candidate-f13917f6fc9d8930|0.90|0.50|all0|146|140|0.00947621|0.80221987|281.01190|

Ranking uses unrounded values. These numbers are independent Binomial reference
calculations, not hybrid positive-decision probabilities. They cannot select a
winner. The manifest has actual JSON `selected_candidate_id: null` and R `NULL`.
Every planning map remains uncalibrated. An empty formal admissible set must remain
`no_admissible_design`; no grid, threshold, seed or R expansion is authorized.

## MC acceptance and future selection

Use the lower endpoint of a two-sided95% Clopper–Pearson interval from r positives
and the upper endpoint from r+u positives among all2000 requested slots. Each
endpoint is a one-sided97.5% bound. Accept only U0≤0.05 and L1≥0.80. Therefore:

- H0 requires r0+u0≤80: U(80)=0.04953834, while U(81)=0.05008855.
- H1 requires r1≥1636: L(1636)=0.80037800, while L(1635)=0.79986070.

These count cutoffs express MC conservatism; they do not replace the scientific
probability targets. Missing requested slots stay in the denominator. Software or
data errors stop and save a unique failure snapshot; they are never statistical
nonrejections. Incomplete execution cannot produce a transferable winner.

Among admissible, enrollment-evaluable candidates, minimize estimated H1 actual
new enrollment; ties favor greater unrounded conservative r1/R, lower max M,
lower mean M including zeros, then ascending eta/thetaU. Report enrollment MCSE.
These pi probabilities include Stage1 benchmark-based early positives and are not
comparative ATE power or uniform Type I error control over all ATE-null settings.
Candidate selection does not confer fixed-rule MC coverage on the winner.

## Reserved RNG and unexecuted tasks

The new seed is20261106, with the existing L'Ecuyer component-stream scheme.
44,000 component states are reserved:2000 replicates×2 scenarios×11 components.
They are distinct from1884 unique registered states in19 saved schedules covering
batches4–11. Candidate comparisons share the scenario/replicate component states
where applicable; different cohorts do not imply identical bootstrap indices.

All12,000 task rows are `reserved_not_started`, without patient rows or results.
These are future reservations, not consumed MC samples. A future launcher must
refresh the full registry, verify reservation ownership and exact frozen plan,
and intentionally reuse this task's own reservation rather than regard it as a
foreign collision. The old production registry default omits batches8–11;
the preflight explicitly includes them without changing historical dispatchers.
Validation has no plan/streams allocated here and still requires a real winner.

## Resource readiness: not_ready

Observed host:8 logical/physical cores,16GiB RAM, approximately6.46GiB available
disk at the recorded snapshot. The frozen profile uses1 worker, with
`launch_authorized=false`. At most12,000 trial tasks would imply12million planning
cohorts and12million primary bootstrap draws, or up to24million attempts if both
whole-analysis branches are needed. Stopping/M=0 paths reduce downstream work.

Batch11 kernel rates give about55.7 hours of all-Stage2 planning plus primary
hybrid-bootstrap work on this workload. This is work-unit arithmetic, not an
end-to-end runtime estimate or upper bound; it excludes preparation, full-context
hashing, I/O, Firth retries and fallback costs.

Three blockers remain explicit:

1. Formal peak memory and serialization-copy overhead are unmeasured. The current
   formal preparer eagerly builds4000 shared reservoirs. Covariate payload
   arithmetic alone is90.72MB and is not peak memory.
2. Full-budget representative/failure/metadata/atomic-copy storage bounds and a
   disk reserve have not been established. Existing production retention keeps
   compact checkpoints for all tasks, predeclared first H0/H1 full audits per
   mapping, and failure snapshots. Small-debug sizes are proxies only.
3. The current runner hashes its complete shared-reservoir context per trial.
   At formal R this can create substantial serialization work and transient
   allocations. Its formal-scale cost has not been measured.

Do not use `prepare_hybrid_calibration()` as a dry run: it generates reservoirs.
Resolve resource readiness in a separately authorized engineering step before
launch. This preflight has no launch option and does not certify host capacity.

## Audit, checks and preserved attempts

Final audit: `results/batch12_preflight/20261027_batch12/`.
Independent math/source/stream verification, unit-test logs, resume evidence and
historical SHA256 preservation checks are in `results/batch12_verification/`.
The delivered report distinguishes all computation from scientific execution.
All92 local checks and3238 independent checks passed. Completed-task resume
preserved all29 payload files without recomputation. Modified mapping, RNG and
budget artifacts were rejected before scientific execution. All2211 historical
files retained their original SHA256 values.

Two initial technical attempts are retained separately, with source snapshots:
the first exposed a wrapper-value manifest-write error; the second exposed the
legacy JSON sanitizer's NULL representation. Both were corrected only in new
preflight code and covered by regression checks. Their deterministic calculations
and unconsumed reservations were not promoted to calibration evidence. The same
declared grid and RNG reservation were rechecked under the final corrected source;
no extra MC trials, patients or bootstrap resamples were added.

Patients generated=0; reservoirs generated=0; predictive cohorts generated=0;
bootstrap draws=0; full trials=0; formal calibration=0; formal validation=0.
The computations performed are PoP/PreP enumeration, reference screening, CP
arithmetic, source/integrity checks and deterministic RNG-state reservation.
