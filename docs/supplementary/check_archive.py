"""Check the public source inventory and, optionally, a private review copy."""
import argparse
import csv
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
RECOVERY = Path("exports/TSAH-EC-supplementary-collect-recovery")
META = json.loads((HERE / "version.json").read_text())


def require(ok, what):
    if not ok:
        raise SystemExit("FAIL: " + str(what))


def sha(data):
    return hashlib.sha256(data).hexdigest()


def check_files(review):
    home = None
    if review:
        hashes = META["review_copy_sha256"]
        require(len(hashes) == 13, "review inventory")
        for name, expected in hashes.items():
            require(sha((review / name).read_bytes()) == expected, name)
        config = json.loads((review / "configuration.json").read_bytes())
        home = str(Path(config["output_dir"]).parents[1]).encode()
    with (HERE / "sources.csv").open(newline="") as f:
        rows = list(csv.DictReader(f))
    paths = [Path(r["path"]) for r in rows]
    require(len(set(paths)) == len(rows) == 79, "source inventory")
    require(sum(r["role"] == "runtime" for r in rows) == 14, "runtime inventory")
    for path, row in zip(paths, rows):
        require(not path.is_absolute() and ".." not in path.parts, path)
        public = (ROOT / path).read_bytes()
        require(sha(public) == row["sha256"], path)
        if home or row["archive_sha256"] == row["sha256"]:
            original = public.replace(b"/example/rcc", home) if home else public
            require(sha(original) == row["archive_sha256"], path)
            require(hashlib.md5(original).hexdigest() == row["archive_md5"], path)
    print("PASS: 79 source, configuration and reference files", flush=True)
    if home:
        print("PASS: 13 private review files and all original archive hashes", flush=True)
    return paths


def export_sources(review, target):
    """Restore the original source layout in a new, private directory for inspection."""
    config = json.loads((review / "configuration.json").read_bytes())
    home = str(Path(config["output_dir"]).parents[1]).encode()
    with (HERE / "sources.csv").open(newline="") as f:
        sources = list(csv.DictReader(f))
    target.mkdir(mode=0o700, exist_ok=False)
    bundles = {"TSAH-EC-supplementary": [], RECOVERY.name: []}
    for row in sources:
        path = Path(row["path"])
        if row["role"] == "recovery":
            bundle = RECOVERY.name
            relative = path.relative_to(RECOVERY)
        elif row["role"] in ("base", "runtime", "prior_reservations"):
            bundle = "TSAH-EC-supplementary"
            relative = path
        else:
            continue
        content = (ROOT / path).read_bytes().replace(b"/example/rcc", home)
        require(sha(content) == row["archive_sha256"], path)
        output = target / bundle / relative
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_bytes(content)
        if relative.suffix in (".sh", ".sbatch"):
            output.chmod(0o700)
        bundles[bundle].append(f"{sha(content)}  {relative.as_posix()}\n")
    for name, lines in bundles.items():
        (target / name / "SHA256SUMS").write_text("".join(sorted(lines)))
    print("Restored private sources only. Keep this directory outside Git.")


def tests(paths, tmp):
    # Work on copies. Keep fixture output and mock Slurm commands in this folder.
    for path in paths:
        target = tmp / path
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / path, target)
        if target.suffix in (".sh", ".sbatch"):
            subprocess.run(["bash", "-n", target], check=True)
    controller = tmp / "tests/supplementary/test_controller.R"
    controller.write_text(controller.read_text().replace('tmpdir = "/private/tmp"', 'tmpdir = tempdir()'))
    # The recovery unit fixture expects the 2026-11-24 deployment layout.
    reporter = tmp / "exports/TSAH-EC-supplementary-RCC-20261124/TSAH-EC-supplementary/R/reporting"
    reporter.mkdir(parents=True)
    shutil.copy2(tmp / "R/reporting/aim1_tables.R", reporter)
    rscript = shutil.which("Rscript")
    require(rscript, "Rscript on PATH")
    env = {k: v for k, v in os.environ.items() if not k.startswith("TSAHEC_")}
    env.update(TMPDIR=str(tmp), TSAHEC_TEST_RSCRIPT=rscript)
    r = [rscript, "--vanilla"]

    def run(cmd):
        subprocess.run(cmd, cwd=tmp, env=env, check=True)

    run(r + ["-e", """
      ns <- asNamespace("tsahec")
      stopifnot(identical(ns$.tsahec_package_provenance()$source_commit, commandArgs(TRUE)[1L]))
      for (path in list.files(pattern="[.]R$", recursive=TRUE)) invisible(parse(file=path))
    """, META["science_package_commit"]])
    run(r + [controller])
    run(r + ["tests/supplementary/test_reporting.R"])
    run(r + [RECOVERY / "tests/test_adapter.R", RECOVERY, "."])
    for name in ("test_cli_paths.py", "test_shell_guards.py"):
        run([sys.executable, Path("scripts/server_supplementary/tests") / name])
    print("PASS: controller, reporting, recovery, CLI preview and mock scheduler checks")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--review", type=Path, help="private supplementary_run01 directory")
    parser.add_argument("--tests", action="store_true", help="run isolated engineering tests")
    parser.add_argument("--export-sources", type=Path, help="new private directory for original sources")
    options = parser.parse_args()
    if options.export_sources:
        if not options.review:
            parser.error("--export-sources requires --review")
        location = options.export_sources.resolve()
        require(location != ROOT and ROOT not in location.parents, "choose a directory outside Git")
        private = options.review.resolve()
        require(location != private and private not in location.parents, "keep the review read-only")
    inputs = check_files(options.review)
    if options.export_sources:
        export_sources(options.review, options.export_sources)
    if options.tests:
        with tempfile.TemporaryDirectory(prefix="supplementary-") as folder:
            tests(inputs, Path(folder).resolve())
