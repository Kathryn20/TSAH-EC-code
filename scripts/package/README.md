# Package construction — maintainer entry

`stage_tsahec.R` is the single package-source preparation command. It reads the
maintained `R/source_manifest.R` inventory; do not copy R files manually into an
installed library or maintain a second edited engine.

The planned package scope combines the production engine, Aim 1 fixed-input
engine and Table 8 reporting. It excludes user front doors, user batch helpers,
tests, historical audits and development pilots. Public APIs and remaining
installation checks are listed in [the API plan](../../docs/code_usage/PACKAGE_API_PLAN.md).

When a new package build is separately authorized, supply three paths:

```text
Rscript --vanilla scripts/package/stage_tsahec.R REPO NEW_PACKAGE_DIR SOURCE_METADATA
```

`SOURCE_METADATA` contains `commit.txt`, `tree.tsv` (canonical repository path and
Git blob ID), and `maintainer.dcf`. The command verifies canonical sources against
that commit before staging. Package-only path/provenance adaptations are recorded
separately in the package source manifest.

`installed_runtime.R` resolves sealed source fingerprints inside the package and
retains explicit prior-RNG-registry requirements for formal calibration and
validation. The Aim 1 adapter replaces repository source lookup; its eligibility,
statistical rules and component streams are unchanged.

This refactor only updates the construction scaffold. No package has been staged,
built, installed or deployed for it. Existing `tsahec 0.1.0` installations and
running server jobs keep their original sources and provenance. Package acceptance
must later be performed from outside the repository in a separate library.
