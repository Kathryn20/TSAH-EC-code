# Aim 1 local source files

This ZIP contains the 20 R source files needed for the current Aim 1 single-replicate interface, with the original directory structure. It is a source folder, not an installable R package.

## Mac mini: first loading step

1. Download tsahec_aim1_sources_20261105.zip using GitHub's Download raw file button.
2. Double-click the ZIP in Finder.
3. Move the extracted TSAH-EC-Aim1 folder to Desktop. Keep its R/common, R/design and R/simulation subfolders.
4. Open a NEW RStudio session. Run only this loading check:

~~~r
setwd(path.expand("~/Desktop/TSAH-EC-Aim1"))

lib <- path.expand("~/Library/R/tsahec-library")
if (dir.exists(lib)) .libPaths(c(lib, .libPaths()))

source("R/load_aim1.R")

c(
  prepare_aim1_plan = exists("prepare_aim1_plan", mode = "function"),
  run_aim1_replicate = exists("run_aim1_replicate", mode = "function")
)
~~~

Expected: TRUE for both functions. This check loads definitions; it does not run a replicate.

The existing installed tsahec package can remain in its existing library. Do not copy these files into that installation and do not run install.packages() on this ZIP.

## Next step

Use the Aim 1 user manual for explicit settings and a new task:
https://github.com/Kathryn20/TSAH-EC-code/blob/main/docs/code_usage/AIM1_USER_MANUAL_EN.md

M=140 is supplied_debug. No formal Aim 1 batch, shift profile, formal-M handoff or Tables 3--7 exporter is provided. The previously identified conduct-error snapshot gap remains pending; this delivery does not fix or certify it.

The ZIP contains no patient data or historical audit. Include applicable prior RNG schedules from the execution computer and other locations when preparing a new plan. Loading source files does not rebuild or replace the package used by an existing Aim 2 task.

## Integrity

SHA256SUMS inside the extracted folder checks all 20 R files and this README.
The adjacent .zip.sha256 checks the downloaded ZIP itself.
