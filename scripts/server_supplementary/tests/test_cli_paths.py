#!/usr/bin/env python3
"""Actual R CLI preview from copied source paths; allocates no stream or patient."""
from pathlib import Path
import os
import json
import shutil
import subprocess
import tempfile


PROJECT = Path(__file__).resolve().parents[3]
FILES = ["user/supplementary_rcc.R", "R/simulation/aim1_rcc_engine.R",
         "R/simulation/aim1_rcc.R", "R/reporting/supplementary_tables.R",
         "R/simulation/supplementary_rcc.R",
         "scripts/server_supplementary/run_supplementary.R",
         "scripts/server_supplementary/supplementary_config.R"]
executable = os.environ.get("TSAHEC_TEST_RSCRIPT")
if not executable:
    executable = "/opt/homebrew/bin/Rscript" if Path("/opt/homebrew/bin/Rscript").exists() else shutil.which("Rscript")
if not executable:
    raise RuntimeError("Set TSAHEC_TEST_RSCRIPT to the local accepted Rscript")

with tempfile.TemporaryDirectory(prefix="tsahec-supp-cli-paths-") as temporary:
    for name in ("project with spaces", "literal~+~project"):
        project = Path(temporary) / name
        for path in FILES:
            target = project / path
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(PROJECT / path, target)
        entry = str(project / "scripts/server_supplementary/run_supplementary.R")
        if "~+~" in name:
            # Rscript itself decodes literal ~+~ before opening a file. Exercise
            # the CLI's raw-existing-path branch through R source() and explicit
            # commandArgs(), so the test reaches our own resolution logic.
            entry_expression = "paste0(" + ",intToUtf8(c(126L,43L,126L)),".join(
                json.dumps(part) for part in entry.split("~+~")) + ")"
            expression = ("entry <- " + entry_expression + "; scope <- new.env(parent=globalenv()); "
                          "scope$commandArgs <- function(trailingOnly=FALSE) "
                          "if (trailingOnly) 'preview' else paste0('--file=',entry); "
                          "sys.source(entry,envir=scope)")
            invocation = [executable, "--vanilla", "-e", expression]
        else:
            invocation = [executable, "--vanilla", entry, "preview"]
        result = subprocess.run(invocation, env=os.environ, text=True, capture_output=True)
        if result.returncode:
            raise AssertionError(result.stdout + result.stderr)
        assert "batch_id" in result.stdout
        assert "kappa_030" in result.stdout and "historical_plus_020" in result.stdout
        label = "CLI raw-existing-path branch" if "~+~" in name else "actual Rscript CLI preview"
        print("PASS:", label, "from", name)
