# Compatibility name for the current source-responsibility checks.
# The original 2026-10-28 point-in-time suite remains in the refactor snapshot.
# This entry performs structural checks only, never simulations.
run_code_layout_tests <- function(audit_dir = tempfile("code_layout_checks_")) {
  source("tests/test_source_responsibilities.R", local = FALSE)
  run_source_responsibility_tests(audit_dir)
}
