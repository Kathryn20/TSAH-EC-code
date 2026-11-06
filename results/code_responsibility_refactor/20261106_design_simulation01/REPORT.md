# Design/simulation responsibility refactor — 2026-11-06

## Scope

Overleaf remote HEAD was checked as
`f7494c47be9e8f1caee6365d8affeedfb35d93d6`, matching the local manuscript checkout.
No manuscript, installed package, server deployment or historical audit was edited.
The migration plan was saved before implementation; `source_before/` contains the
pre-change files and `before_manifest.json` records their SHA-256 values.

## Changes

- Source PS and final analysis files renamed by responsibility.
- EC planning/screening/ESS remains design; synthetic review and candidate-sequence
  Stage 2 implementation moved to simulation.
- Matching forecast remains design; Matching/planning-only simulation execution
  moved to simulation. No second copy of a scientific function was introduced.
- DGP renamed `data_generation.R`.
- Legacy input contracts separated from common RNG/audit/error support.
- Qualified production simulation runtime moved from common to simulation,
  without changing any function expression or qualification criterion.
- Source-side Aim 1/Aim 2 user helpers grouped under simulation; the two short
  user entry paths and config/prepare/run APIs remain.
- Explicit design/simulation/aim1/production/package source scopes; canonical
  loader paths; small documented old-basename aliases. Historical fingerprints
  are never translated; old plans become stale rather than re-stamped.
- Package scaffolding now collects one canonical production + Aim 1 + Table 8
  module set and declares two future Aim 1 exports. No staging/build/install was
  performed. User runtimes and development/test/audit files are excluded.
- Active callers/tests and the concise manuals/function map updated. The legacy
  installed-package Aim 2 script is retained byte-identically for compatibility.
  Source-side user dispatch is not represented as an already installed API.

Only front-end input validation changed behavior: Aim 2 rejects malformed or
unknown configuration fields, and preview rejects non-NULL registry/validation
seed inputs its legacy controller would ignore. Scientific settings, formal
budgets, eligibility checks, formulas, fallback and random calls are unchanged.

## Checks actually run

1. Responsibility suite: 145 checks in `source_checks02/` (initial narrower
   `source_checks01/` retained). Fifty-six moved functions have identical parsed
   expressions. Seven fresh-process loader checks block RNG, DGP, trial,
   bootstrap and search calls. Design excludes DGP/simulation adapters;
   validation excludes candidate search; actual imports match declared scopes.
2. Old frozen batch refuses changed/missing source paths before execution;
   old bytes and original fingerprints remain unchanged.
3. State-only old/new comparison at identical inputs: 11 complete-trial streams,
   workflow schedules, production schedules and Aim 1 streams/schedules/tasks/
   truths are identical. The Aim 1 output directory was not created; no patients
   or numeric prediction/bootstrap banks were generated.
4. Two pure package-helper fixtures and package-script parsing passed. The
   package staging script itself was never executed.
5. Eight scoped checks passed: design/reference interface, 62 recruitment checks,
   14 matching-selector checks, Aim 1 method/interface checks (50 interface
   checks), both user-entry mock checks, and Table 8 saved-record/NA checks.
6. Sixty core/user/package R files parsed successfully without executing them.
7. Current manual links and named-function file positions were verified.
8. All 9,366 historical result files in the preservation inventory retain their
   original sizes and SHA-256 values after the checks.

The test logs that print mock packet execution are deterministic fixtures, not
clinical trials. The injected analyzer error is an expected stop-on-error test.
These checks establish structural preservation and component behavior; no new
patient-level numerical trial regression was run or claimed.

## Execution counts and remaining work

New patient generation: 0. Stage 2 trial: 0. Complete two-stage trial: 0.
Predictive cohort simulation: 0. Final bootstrap analysis: 0.
Formal calibration: 0. Independent validation: 0.
Package staging/build/install: 0. Server jobs submitted/changed: 0.

Existing ZIPs, source package archives, installed libraries and server task
sources retain their original versions. Future package construction and installed
namespace acceptance are separate tasks. Existing active server status was not
queried or inferred from local tests.

Aim 1 remains stable-baseline + supplied_debug M. Formal selected-M handoff,
shift profile and final Tables 3–7 exporters remain separate tasks. The known
internal conduct-error snapshot gap was not silently repaired by this structural
refactor. Nothing here establishes statistical calibration or validation.

## Concurrent GitHub edit preserved

Preflight detected remote commit `800fd34deea500dfbe014e21574280946cd0d41a`,
which shortened README. Its deletions were retained and only the refactor's
current navigation was merged. The inspected incoming file and explicit lease
baseline are saved in `remote_parallel_changes/` and `reviewed_remote_bases.json`.
The publish must fast-forward from that fresh main head.

The initial per-file API blob upload hit GitHub's secondary rate limit before
any branch update. Transport was changed to one native non-force Git push, followed
by a fresh independent Git repository fetching the selected remote blobs in bulk.
No R checks or simulations were rerun for this transport change.
