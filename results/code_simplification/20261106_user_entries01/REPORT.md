# Aim 1 / Aim 2 user-entry cleanup — 2026-11-06

## Scope and result

The daily user path is reduced to `user/simulation_aim1.R` and
`user/simulation_aim2.R`, with explicit configure → prepare → run calls.
Scientific kernels, historical audits, manuscript files, installed libraries and
active server deployments were not changed.

- Aim 1: a thin `R/workflows/aim1_user_runtime.R` adapter reuses the existing
  fixed-input engine; saves requested task status and combined method rows;
  verifies complete tasks before skipping them on resume; stops on failed or
  partial task directories without overwriting.
- Aim 2: a definitions-only facade privately loads the unchanged installed-package
  runner. Preview/formal mode, source, grid, budget and qualification rules remain
  in that runner. Preview does not ingest the formal cross-machine RNG registry.
- Both entries discover the maintained tree from their own file, resolve caller
  paths before changing directories, and restore the caller's working directory.
- README/navigation and two canonical English manuals were shortened. Previous
  versions are retained under `development/history/`.
- Four obsolete standalone preview/probe scripts moved from `scripts/package/`
  to `development/legacy_package_previews/` with byte-identical contents.
  `archived_files.csv` records old paths, new paths and SHA-256.
- Existing server controllers, server smoke script, core loaders, prototypes and
  compatibility wrappers remain available. Prototype-named shared kernels remain
  active code and were not deleted.

## Checks actually executed

- `tests/test_aim1_user_entry.R`: PASS. Deterministic mock records only;
  source/sys.source from another cwd, caller-relative paths, no source RNG draw,
  plan/record identities, manifest/hash changes, complete-task skips, missing-task
  dispatch, partial-task rejection, software-error state and cwd restoration.
- `tests/test_aim2_user_entry.R`: PASS. Mocked dispatch only;
  definitions/configuration have no package/RNG/plan side effects; preview/formal
  argument forwarding, paths, resume forwarding and error cwd restoration.
- Extracted ZIP: all member hashes verified; both entry files imported in an
  unrelated working directory with no package or RNG initialization; all 24 R
  files parsed successfully.
- Original 51 R files and the old Aim 2 runner: SHA-256 unchanged.
- Four archived scripts: SHA-256 unchanged.
- Existing package archive SHA-256 remains
  `366e3f8179b4a3ad414222232913662219dbef22b56fc11adad342f5681e3d95`.

These checks establish the user interface and preservation contracts. They do
not repeat numerical/statistical regression or establish design calibration.
Historical point-in-time layout tests, historical audits, full patient-level
regressions, server execution and Table 3–7 production exports were not run.

## Clean distribution

`TSAH-EC-user_20261106.zip` contains 24 R files, the two entry paths, the concise
manuals/file map and the unchanged existing source package. Tests, development
pilots and historical results are excluded. `delivery_manifest.json`, internal
`MANIFEST.json` and `SHA256SUMS` record its exact contents.

This is a source/user distribution, not a new package build. Aim 1 loads current
repository dependencies; Aim 2 uses the separately installed package and its
existing provenance. New plans must be prepared on the execution computer.
Do not replace frozen task sources or an active server installation with this ZIP.

## Outstanding scientific/production work

Aim 1 remains stable-baseline + supplied_debug M. Formal selected-M handoff,
shift profile and final Tables 3–7 exporters remain unimplemented. The existing
intermediate conduct-error snapshot gap is not repaired by the wrapper; failed
packets stop rather than silently resume. Supplied fixed-input rejections do not
estimate complete-trial pi+ or conditional q_j.

Aim 2 qualification and independent-validation boundaries are unchanged. This
cleanup does not select a rule or certify any budget. Server job status was not
queried and no running deployment was modified.

Actual new patient/trial/predictive/bootstrap/calibration/validation executions:
0. Package builds/installs: 0. Server jobs submitted or altered: 0.
