# Development workflows

- `debug/`: finite workflow controllers, fixture builders, historical fixed-input entry.
- `pilots/`: isolated Source PS, prediction, true-X, and numeric-budget diagnostics.
- `preflight/`: Batch 12 preparation/resource checks without running formal searches.

The shared design/simulation implementation is in `../R/`. Tests are in
`../tests/`; recorded evidence remains in `../results/`. Use the opt-in loaders
listed in the [guide](../docs/CODE_LAYOUT_GUIDE_ZH.md), rather than sourcing all
development files. These workflows cannot qualify a formal winner.

- `legacy_package_previews/`: four superseded standalone installed-package previews,
  kept byte-for-byte outside the active user path.
- `history/`: previous navigation/manual versions retained for traceability.

Daily use starts with the two entries in `../user/`; neither the debug controllers
nor these archived previews belong in the clean user distribution.
