#!/usr/bin/env python3
"""Local shell contract test. Rscript/sbatch are mocked; no scheduler is contacted."""
from pathlib import Path
import hashlib
import json
import os
import shutil
import subprocess
import tempfile


SOURCE = Path(__file__).resolve().parents[1]


def run(command, env, expected=0):
    result = subprocess.run(command, env=env, text=True, capture_output=True)
    if expected == 0 and result.returncode != 0:
        raise AssertionError(result.stdout + result.stderr)
    if expected != 0 and result.returncode == 0:
        raise AssertionError("Expected the guard to stop execution")
    return result


with tempfile.TemporaryDirectory(prefix="tsahec-supp-shell-test-") as temporary:
    root = Path(temporary)
    project = root / "deployment"
    scripts = project / "scripts" / "server_supplementary"
    scripts.mkdir(parents=True)
    for original in SOURCE.iterdir():
        if original.is_file():
            shutil.copy2(original, scripts / original.name)
    mock = root / "mock_Rscript"
    mock.write_text("""#!/bin/bash
set -eu
case "$2" in
  */runtime_environment.R)
    if [ "$3" = paths ]; then
      printf '%s\\n%s\\n' "$SUPP_TEST_RSCRIPT" "$SUPP_TEST_LIBRARY"
    else
      test "$R_LIBS_USER" = "$SUPP_TEST_LIBRARY"
      printf 'PASS: mocked local runtime check\\n'
    fi
    ;;
  */run_supplementary.R)
    printf '%s\\n' "$3" >> "$SUPP_TEST_R_CALLS"
    case "$3" in
      preview|status) printf 'local shell test: %s\\n' "$3" ;;
      *) echo 'STOP: tests never execute prepare or run in R' >&2; exit 99 ;;
    esac
    ;;
  *) exit 98 ;;
esac
""")
    mock.chmod(0o755)
    mockbin = root / "bin"
    mockbin.mkdir()
    sbatch = mockbin / "sbatch"
    sbatch.write_text("""#!/bin/bash
set -eu
count=0
if [ -r "$SUPP_TEST_SCHED_COUNT" ]; then count=$(cat "$SUPP_TEST_SCHED_COUNT"); fi
count=$((count + 1))
printf '%s\\n' "$count" > "$SUPP_TEST_SCHED_COUNT"
printf '%s\\n' "$*" >> "$SUPP_TEST_SCHED_CALLS"
printf '%s\\n' "$count"
""")
    sbatch.chmod(0o755)
    manifest = []
    for path in sorted(project.rglob("*")):
        if path.is_file():
            manifest.append(hashlib.sha256(path.read_bytes()).hexdigest() + "  " +
                            path.relative_to(project).as_posix())
    (project / "SHA256SUMS").write_text("\n".join(manifest) + "\n")
    output = root / "results"
    env = dict(os.environ, PATH=str(mockbin) + os.pathsep + os.environ["PATH"],
               TSAHEC_SUPPLEMENTARY_PROJECT=str(project),
               TSAHEC_SUPPLEMENTARY_OUTPUT=str(output),
               TSAHEC_SUPPLEMENTARY_BOOTSTRAP_RSCRIPT=str(mock),
               TSAHEC_SUPPLEMENTARY_VALIDATION_REVIEW=str(root / "validation"),
               SUPP_TEST_RSCRIPT=str(mock), SUPP_TEST_LIBRARY="/accepted/library:/other/library",
               SUPP_TEST_R_CALLS=str(root / "r_calls.txt"),
               SUPP_TEST_SCHED_COUNT=str(root / "scheduler_count.txt"),
               SUPP_TEST_SCHED_CALLS=str(root / "scheduler_calls.txt"))
    wrapper = scripts / "submit_supplementary.sh"

    run(["bash", str(wrapper), "check"], env)
    assert not Path(env["SUPP_TEST_SCHED_COUNT"]).exists()
    assert not output.exists()
    run(["bash", str(wrapper), "prepare"], env)
    assert Path(env["SUPP_TEST_SCHED_COUNT"]).read_text().strip() == "1"
    assert not output.exists()
    launch = Path(str(output) + ".launch")
    assert (launch / "submitted_script.sbatch").exists()
    assert (launch / "prepare.command.txt").exists()
    assert (launch / "submission_environment.tsv").exists()
    assert (launch / "job_ids.tsv").read_text().endswith("prepare\t1\n")
    run(["bash", str(wrapper), "prepare"], env, expected=1)
    assert Path(env["SUPP_TEST_SCHED_COUNT"]).read_text().strip() == "1"

    output.mkdir()
    (output / "frozen.rds").write_text("local test placeholder; never read by a real R process")
    run(["bash", str(wrapper), "submit"], env)
    assert Path(env["SUPP_TEST_SCHED_COUNT"]).read_text().strip() == "3"
    submission = output / "submission"
    assert (submission / "job_ids.tsv").read_text() == "stage\tjob_id\narray\t2\ncollect\t3\n"
    assert "--dependency=afterok:2" in (submission / "collect.command.txt").read_text()
    assert (submission / "submitted_array.sbatch").exists()
    assert (submission / "submitted_collect.sbatch").exists()
    assert "R_LIBS_USER\t/accepted/library:/other/library" in (submission / "submission_environment.tsv").read_text()
    run(["bash", str(wrapper), "submit"], env, expected=1)
    assert Path(env["SUPP_TEST_SCHED_COUNT"]).read_text().strip() == "3"
    calls = Path(env["SUPP_TEST_R_CALLS"]).read_text().splitlines()
    assert all(command in ("preview", "status") for command in calls)
    print(json.dumps(dict(status="passed", local_mock_scheduler_calls=3,
                          actual_scheduler_calls=0, R_trial_or_prepare_calls=0,
                          check_submits_zero=True, duplicate_prepare_rejected=True,
                          duplicate_array_rejected=True, collect_afterok_recorded=True)))
