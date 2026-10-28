# Command-line entries

- `run/`: implementations of finite workflow, pilot, and preflight commands.
- `verify/`: implementations of local checks and saved-input regression commands.
- Root `run_*.R` and `verify_*.R`: preserved thin compatibility entries.
- Root `restore_*` and dependency installation scripts retain their original roles.

Run commands from the repository root with `/opt/homebrew/bin/Rscript`.
Read the [current guide](../docs/CODE_LAYOUT_GUIDE_ZH.md) before choosing an entry.
Historical audit plans cannot silently resume under relocated source files.
