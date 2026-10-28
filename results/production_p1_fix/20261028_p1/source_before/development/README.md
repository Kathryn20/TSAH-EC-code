# Development workflows

- `debug/`: finite workflow controllers, fixture builders, historical fixed-input entry.
- `pilots/`: isolated Source PS, prediction, true-X, and numeric-budget diagnostics.
- `preflight/`: Batch 12 preparation/resource checks without running formal searches.

The shared design/simulation implementation is in `../R/`. Tests are in
`../tests/`; recorded evidence remains in `../results/`. Use the opt-in loaders
listed in the [guide](../docs/CODE_LAYOUT_GUIDE_ZH.md), rather than sourcing all
development files. These workflows cannot qualify a formal winner.
