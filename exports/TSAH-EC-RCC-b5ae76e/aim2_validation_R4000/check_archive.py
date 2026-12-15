"""Verify the archived R4000 sources. Never submit a job or execute a trial."""
import argparse
import csv
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
META = json.loads((HERE / "version.json").read_text())
FIX = META["launcher_bundle"]
FINAL = "aim2-validation-R4000-b5ae76e-finalize"
HOME = b"@RCC_HOME@"


def check(ok, message):
    if not ok:
        raise SystemExit("FAIL: " + message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def verify_review(review):
    """Use the separately shared original files to check the public projection."""
    for name, key in [
        ("budget_amendment.json", "amendment_json_sha256"),
        ("budget_amendment.rds", "amendment_rds_sha256"),
        ("requested_tasks.csv", "requested_tasks_sha256"),
    ]:
        check(sha((review / name).read_bytes()) == META[key], name)
    for name, expected in META["review_copy_sha256"].items():
        check(sha((review / name).read_bytes()) == expected, name)
    original = json.loads((review / "budget_amendment.json").read_bytes())
    for key, value in META["amendment_fields"].items():
        check(original[key] == value, key)
    plan = json.loads((review / "workflow/validation_plan.json").read_bytes())
    inputs = {Path(x["path"]).name: x["md5"] for x in plan["source_fingerprints"]}
    check(len(inputs) == len(plan["source_fingerprints"]) == 38
          and inputs == META["plan_input_md5"], "plan input manifest")
    env = plan["runtime_environment"]
    package_order = ("brglm2", "detectseparation", "jsonlite")
    check({k: env[k] for k in ("R_version", "platform")} ==
          {k: META["runtime"][k] for k in ("R_version", "platform")} and
          env["package_versions"] == [META["runtime"]["package_versions"][k] for k in package_order],
          "recorded runtime")
    check(plan["validation_plan_signature"] == META["validation_plan_signature"],
          "validation plan signature")
    saved = review / "validation_plan.rds"
    if saved.exists():
        check(sha(saved.read_bytes()) == META["validation_plan_rds_sha256"], saved.name)
    print("PASS: amendment fields, requested tasks and 38 recorded plan fingerprints")
    return str(Path(original["searched_roots"][0]).parent).encode()


def sources(review):
    home = verify_review(review) if review else None
    with (HERE / "sources.csv").open(newline="") as f:
        rows = list(csv.DictReader(f))
    data = {}
    for row in rows:
        path = Path(row["path"])
        check(not path.is_absolute() and ".." not in path.parts, str(path))
        raw = (HERE / path).read_bytes()
        check(sha(raw) == row["sha256"], str(path))
        template = path.suffix == ".in"
        check(template == (HOME in raw), str(path))
        key = path.with_suffix("") if template else path
        check(key not in data, "duplicated source")
        if home or not template:
            restored = raw.replace(HOME, home) if template else raw
            check(sha(restored) == row["rcc_sha256"], "original " + str(key))
            if review and (key.name == "budget_amendment.R" or
                           key.name in ("configure.R", "validation_job.R", "submit_validation.sbatch")):
                source = review if key.name == "budget_amendment.R" else review / "launcher"
                check((source / key.name).read_bytes() == restored, key.name)
        # Test copies always point to a dummy home, including when a review is given.
        data[key] = raw.replace(HOME, b"/example/rcc")
    check(len(data) == 17, "expected 17 source and test files")
    print("PASS: 17 public source hashes" + (" and 17 original hashes" if home else ""))
    return data


def tests(data, work):
    # Private fixtures only. Leave the frozen sources and installation untouched.
    for key, raw in data.items():
        path = work / key
        path.parent.mkdir(parents=True, exist_ok=True)
        if "tests" in key.parts:
            raw = raw.replace(b"/private/tmp", str(work).encode())
        path.write_bytes(raw)
        if path.suffix in (".sbatch", ".sh"):
            subprocess.run(["bash", "-n", path], check=True)
    fix = work / FIX
    final = work / FINAL
    for folder in (fix, final):
        lines = [f"{sha(p.read_bytes())}  {p.relative_to(folder)}\n"
                 for p in sorted(folder.rglob("*")) if p.is_file()]
        (folder / "SHA256SUMS").write_text("".join(lines))
    # The historical launcher fixture reads the partition checker as a separate file.
    scratch = work / "tsahec-validation-launcher-tests"
    scratch.mkdir()
    preflight = (fix / "preflight_on_rcc.sh").read_text()
    checker = preflight.split("<<'RSCRIPT'\n", 1)[1].split("\nRSCRIPT\n", 1)[0]
    (scratch / "partition_check.R").write_text(checker + "\n")
    shim = scratch / "bin/sha256sum"
    shim.parent.mkdir()
    shim.write_text('#!/bin/sh\nexec /usr/bin/shasum -a 256 "$@"\n')
    shim.chmod(0o700)
    r = ["Rscript", "--vanilla"]
    subprocess.run(r + ["-e", """
      ns <- asNamespace("tsahec")
      stopifnot(identical(ns$.tsahec_package_provenance()$source_commit, commandArgs(TRUE)[1L]))
      check <- function(n) ns$.production_budget(list(R=n, B=1000L, B_boot=1000L), TRUE, "validation")
      stopifnot(check(5000L)$R == 5000L, inherits(try(check(4000L), silent=TRUE), "try-error"))
      for (p in list.files(pattern="[.]R$", recursive=TRUE)) invisible(parse(file=p))
      cat("PASS: original 5000 budget guard and R syntax\\n")
    """, META["source_commit"]], cwd=work, check=True)
    for folder, name, arg in [
        (fix, "adapter", fix / "budget_amendment.R"),
        (fix, "reservation", fix / "prepare.R"),
        (fix, "transport", fix / "budget_amendment.R"),
        (fix, "launcher", fix),
        (final, "finalization", final),
    ]:
        subprocess.run(r + [folder / "tests" / (name + "_checks.R"), arg], cwd=work, check=True)
    subprocess.run([sys.executable, final / "tests/shell_guards.py", final], cwd=work, check=True)
    print("PASS: six isolated engineering checks")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--review", type=Path, help="local directory with the original R4000 records")
    parser.add_argument("--tests", action="store_true", help="run synthetic engineering checks")
    args = parser.parse_args()
    inputs = sources(args.review)
    if args.tests:
        with tempfile.TemporaryDirectory(prefix="r4000-") as temp:
            tests(inputs, Path(temp).resolve())
