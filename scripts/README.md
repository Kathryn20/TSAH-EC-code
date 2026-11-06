# Maintainer commands

Ordinary users start with the two [user entries](../user/README.md).

- `package/`: package staging, installed-runtime adapter, existing Aim 2 runner and server smoke.
- `server_calibration/`, `server_comparison_calibration/`: preserved deployed controllers.
- `run/`: finite debug, pilot and preflight commands.
- `verify/`: local checks and saved-input regression commands.
- Root run/verify wrappers: historical compatibility entry points.

Four superseded standalone package previews were moved byte-for-byte to
`../development/legacy_package_previews/`. The original package runner and server
controllers were not changed. No active server job is updated by this cleanup.
