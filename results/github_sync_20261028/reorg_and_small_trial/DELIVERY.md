# Reorganized engine and finite-trial audit delivery — 2026-10-28

This delivery is explicitly authorized for the private repository main branch.
No R, tests, DGP, bootstrap, simulation, calibration or validation is executed by
this synchronization task. Earlier results keep their original source labels.

- Current execution mechanism: `docs/code_usage/CURRENT_RUN_MECHANISM_ZH.md`.
- Current layout/function navigation: `docs/CODE_LAYOUT_GUIDE_ZH.md` and
  `docs/code_review/CURRENT_FUNCTION_INDEX_ZH.md`.
- Full directory-migration evidence, original source snapshots and both saved-input
  regression packets: `results/code_layout_migration/20261028_layout01/`.
- Complete earlier finite-trial audit (564 original workflow/meta files):
  `results/small_trial_delivery/20261028_run01/complete_audit.tar.xz`, with whole-
  archive and per-member SHA256 manifests and safe read-only extraction instructions.
- Independent no-R integrity review: `results/github_sync_20261028/independent_local_review/`.

The migration contains the previously unsynchronized fixture-shape, audit-semantic
and exact-state replay fixes. Old moved R implementation paths are removed;
13 original loaders and 15 old command paths remain as compatibility entries.
Formal production P1/resources remain unresolved; the true winner remains null.

`delivery_manifest.json` records each scoped file's size, SHA256 and Git blob ID,
and the exact old-path removals against main commit 915e73a. The manifest excludes
itself to avoid a self-referential digest; the external synchronization plan and
remote readback check cover the manifest too. Existing remote historical result
files outside this delivery are preserved by their exact tree/blob IDs.

The migration's historical completion/current_source_manifest records describe
its own completed local task. Later documentation updates are recorded here,
without changing that earlier evidence or re-running its computations.
