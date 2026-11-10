# Calibration manuscript-default alignment

Verified Overleaf commit `3d0b1ae7003dbf4a1f31d1f49696b991903c23bb`.
The local Calibration constructor now defaults to M=101:200, eta=.90:.99
in .01 steps and theta_U={.50,.60,.70,.80}: 40 threshold pairs.
The constructor records this manuscript commit. Stage 1, priors, n_H=300,
reference screening, MC criteria, max_shortlist=3 and local-debug budgets
are unchanged. The manual distinguishes these defaults from its explicit
small-grid debug example. Existing frozen reference-only scans remain historical.

82 local Calibration checks and 130 Validation-entry compatibility checks passed.
Tests cover constructor-to-search propagation, no caller RNG consumption,
tiny exact PreP comparisons, empty-search behavior and pre-RNG handoff stops.
No full default-grid search, random trial, bootstrap, formal calibration or
formal validation was run. An initial isolated Validation test lacked jsonlite
in its default R library; its log is retained. The unchanged test passed with
the existing project .prototype-lib specified through R_LIBS_USER.

All 496 files in the previous local Calibration/Validation audits retain their
original SHA256 values. Before snapshots and current source hashes are saved.
Previously frozen plans retain their source binding and are not restamped for
the new constructor version. The R package was not rebuilt.
