#!/usr/bin/env python3
"""Local shell contracts with unit-only Rscript and scheduler executables.

No R process, real Slurm command, patient generator or analysis is executed.
The placeholder frozen files below are not validation or simulation evidence.
"""
from pathlib import Path
import hashlib
import json
import os
import shutil
import subprocess
import tempfile


SOURCE = Path(__file__).resolve().parents[1]
CHECKS = []


def check(name, condition):
    if not condition:
        raise AssertionError(name)
    CHECKS.append(name)
    print("PASS:", name)


def invoke(wrapper, command, env, succeeds=True):
    result = subprocess.run(["bash", str(wrapper), command], env=env,
                            text=True, capture_output=True)
    if succeeds and result.returncode:
        raise AssertionError(result.stdout + result.stderr)
    if not succeeds and not result.returncode:
        raise AssertionError("Expected a guard to stop " + command)
    return result


class Fixture:
    def __init__(self, parent, name):
        self.root = parent / name
        self.project = self.root / "deployment with spaces"
        scripts = self.project / "scripts" / "server_aim1_shift"
        scripts.mkdir(parents=True)
        for path in SOURCE.iterdir():
            if path.is_file():
                shutil.copy2(path, scripts / path.name)
        self.wrapper = scripts / "submit_aim1_shift.sh"
        self.mockbin = self.root / "bin"
        self.mockbin.mkdir()
        mock_r = self.mockbin / "unit_Rscript"
        mock_r.write_text("""#!/bin/bash
set -eu
case "$2" in
  */runtime_environment.R)
    if [ "$3" = paths ]; then
      printf '%s\\n%s\\n' "$SHIFT_TEST_RSCRIPT" "$SHIFT_TEST_LIBRARY"
    else
      test "$R_LIBS_USER" = "$SHIFT_TEST_LIBRARY"
      printf 'PASS: unit-only mocked runtime check\\n'
    fi
    ;;
  */run_aim1_shift.R)
    printf '%s\\n' "$3" >> "$SHIFT_TEST_R_CALLS"
    case "$3" in
      preview|status) printf 'unit-only metadata command: %s\\n' "$3" ;;
      *) echo 'STOP: no R prepare, run or collect is permitted in this test' >&2; exit 99 ;;
    esac
    ;;
  *) exit 98 ;;
esac
""")
        mock_r.chmod(0o755)
        sbatch = self.mockbin / "sbatch"
        sbatch.write_text("""#!/usr/bin/env python3
from pathlib import Path
import json, os, sys
counter = Path(os.environ['SHIFT_TEST_SCHED_COUNT'])
count = int(counter.read_text()) + 1 if counter.exists() else 1
counter.write_text(str(count))
with open(os.environ['SHIFT_TEST_SCHED_CALLS'], 'a') as out:
    out.write(json.dumps(sys.argv[1:]) + '\\n')
if count == int(os.environ.get('SHIFT_TEST_FAIL_ON_CALL', '0')):
    print('sbatch: error: UNIT_ONLY mock scheduler rejection', file=sys.stderr)
    sys.exit(1)
if count == int(os.environ.get('SHIFT_TEST_MALFORMED_ON_CALL', '0')):
    print('UNIT_ONLY malformed scheduler reply')
else:
    print(str(100000 + count) + ';unit-test-cluster')
""")
        sbatch.chmod(0o755)
        squeue = self.mockbin / "squeue"
        squeue.write_text("""#!/bin/bash
set -eu
for ((i=1; i<=${SHIFT_TEST_USED:-0}; i++)); do printf '%s\\n' "$((900000+i))"; done
""")
        squeue.chmod(0o755)
        sacct = self.mockbin / "sacct"
        sacct.write_text("#!/bin/bash\nprintf 'UNIT_ONLY mocked accounting\\n'\n")
        sacct.chmod(0o755)
        self.output = self.root / "outputs"
        self.env = dict(os.environ,
            PATH=str(self.mockbin) + os.pathsep + os.environ["PATH"],
            TSAHEC_AIM1_SHIFT_PROJECT=str(self.project),
            TSAHEC_AIM1_SHIFT_OUTPUT=str(self.output),
            TSAHEC_AIM1_SHIFT_VALIDATION_REVIEW=str(self.root / "UNIT_NOT_VALIDATION"),
            TSAHEC_AIM1_SHIFT_PRIMARY_RESULTS=str(self.root / "UNIT_NOT_PRIMARY"),
            TSAHEC_AIM1_SHIFT_SUPPLEMENTARY_RESULTS=str(self.root / "UNIT_NOT_SUPPLEMENTARY"),
            TSAHEC_AIM1_SHIFT_BOOTSTRAP_RSCRIPT=str(mock_r),
            SHIFT_TEST_RSCRIPT=str(mock_r),
            SHIFT_TEST_LIBRARY="/UNIT_ONLY/library:/UNIT_ONLY/other-library",
            SHIFT_TEST_R_CALLS=str(self.root / "r_commands.txt"),
            SHIFT_TEST_SCHED_COUNT=str(self.root / "scheduler_count.txt"),
            SHIFT_TEST_SCHED_CALLS=str(self.root / "scheduler_calls.jsonl"),
            SHIFT_TEST_USED="0", SHIFT_TEST_FAIL_ON_CALL="0",
            SHIFT_TEST_MALFORMED_ON_CALL="0")
        manifest = []
        for path in sorted(self.project.rglob("*")):
            if path.is_file():
                manifest.append(hashlib.sha256(path.read_bytes()).hexdigest() +
                                "  " + path.relative_to(self.project).as_posix())
        (self.project / "SHA256SUMS").write_text("\n".join(manifest) + "\n")

    def count(self):
        path = Path(self.env["SHIFT_TEST_SCHED_COUNT"])
        return int(path.read_text()) if path.exists() else 0

    def calls(self):
        path = Path(self.env["SHIFT_TEST_SCHED_CALLS"])
        return [json.loads(line) for line in path.read_text().splitlines()] if path.exists() else []

    def placeholder(self):
        self.output.mkdir()
        (self.output / "frozen.rds").write_text(
            "UNIT_ONLY placeholder; never read by an R process or public evidence loader\n")


with tempfile.TemporaryDirectory(prefix="tsahec-x5-shift-shell-unit-") as temp:
    root = Path(temp)
    fixture = Fixture(root, "normal")
    invoke(fixture.wrapper, "check", fixture.env)
    check("check submits zero jobs and creates no output root",
          fixture.count() == 0 and not fixture.output.exists())

    invoke(fixture.wrapper, "prepare", fixture.env)
    launch = Path(str(fixture.output) + ".launch")
    check("prepare submits one recorded job using its exact saved script snapshot",
          fixture.count() == 1 and not fixture.output.exists() and
          (launch / "job_ids.tsv").read_text() == "stage\tjob_id\nprepare\t100001\n" and
          (launch / "prepare.job_id.txt").read_text() == "100001\n" and
          fixture.calls()[0][-1] == str(launch / "submitted_script.sbatch") and
          (launch / "submitted_script.sbatch").read_bytes() ==
          (SOURCE / "prepare_aim1_shift.sbatch").read_bytes() and
          (launch / "submission_environment.tsv").exists())
    invoke(fixture.wrapper, "prepare", fixture.env, succeeds=False)
    check("duplicate prepare is rejected without another scheduler call", fixture.count() == 1)

    fixture.placeholder()
    invoke(fixture.wrapper, "submit", fixture.env)
    submitted = fixture.output / "submission"
    check("40-task array and afterok collector save both accepted IDs immediately",
          fixture.count() == 3 and
          (submitted / "job_ids.tsv").read_text() ==
          "stage\tjob_id\narray\t100002\ncollect\t100003\n" and
          (submitted / "array.job_id.txt").read_text() == "100002\n" and
          (submitted / "collect.job_id.txt").read_text() == "100003\n" and
          "--dependency=afterok:100002" in fixture.calls()[2] and
          fixture.calls()[1][-1] == str(submitted / "submitted_array.sbatch") and
          fixture.calls()[2][-1] == str(submitted / "submitted_collect.sbatch") and
          "#SBATCH --array=1-40%10" in (submitted / "submitted_array.sbatch").read_text())
    invoke(fixture.wrapper, "submit", fixture.env, succeeds=False)
    check("duplicate full-array submission is blocked", fixture.count() == 3)
    check("accepted runtime and supplementary input path are retained in submission metadata",
          "R_LIBS_USER\t/UNIT_ONLY/library:/UNIT_ONLY/other-library" in
          (submitted / "submission_environment.tsv").read_text() and
          str(fixture.root / "UNIT_NOT_SUPPLEMENTARY") in
          (submitted / "submission_environment.tsv").read_text())

    busy = Fixture(root, "busy_61")
    busy.placeholder()
    busy.env["SHIFT_TEST_USED"] = "61"
    result = invoke(busy.wrapper, "submit", busy.env, succeeds=False)
    check("61 occupied slots reject the 41-slot request before reservation or submission",
          busy.count() == 0 and not (busy.output / "submission").exists() and
          "need 41 free" in result.stderr)

    boundary = Fixture(root, "boundary_59")
    boundary.placeholder()
    boundary.env["SHIFT_TEST_USED"] = "59"
    invoke(boundary.wrapper, "submit", boundary.env)
    check("59 occupied slots permit exactly 40 array tasks plus one collector",
          boundary.count() == 2)

    full = Fixture(root, "prepare_full_100")
    full.env["SHIFT_TEST_USED"] = "100"
    invoke(full.wrapper, "prepare", full.env, succeeds=False)
    check("prepare also requires one available submission slot",
          full.count() == 0 and not Path(str(full.output) + ".launch").exists())

    partial = Fixture(root, "collector_rejected")
    partial.placeholder()
    partial.env["SHIFT_TEST_FAIL_ON_CALL"] = "2"
    invoke(partial.wrapper, "submit", partial.env, succeeds=False)
    record = partial.output / "submission"
    check("collector rejection preserves the already accepted array ID and scheduler replies",
          partial.count() == 2 and
          (record / "job_ids.tsv").read_text() == "stage\tjob_id\narray\t100001\n" and
          (record / "array.job_id.txt").read_text() == "100001\n" and
          not (record / "collect.job_id.txt").exists() and
          "UNIT_ONLY mock scheduler rejection" in
          (record / "collect.sbatch.stderr").read_text())
    invoke(partial.wrapper, "submit", partial.env, succeeds=False)
    check("retry after collector rejection cannot resubmit the accepted array", partial.count() == 2)

    malformed = Fixture(root, "malformed_array_reply")
    malformed.placeholder()
    malformed.env["SHIFT_TEST_MALFORMED_ON_CALL"] = "1"
    invoke(malformed.wrapper, "submit", malformed.env, succeeds=False)
    record = malformed.output / "submission"
    check("ambiguous scheduler replies retain stdout without inventing an accepted ID",
          malformed.count() == 1 and
          "UNIT_ONLY malformed" in (record / "array.sbatch.stdout").read_text() and
          not (record / "array.job_id.txt").exists() and
          (record / "job_ids.tsv").read_text() == "stage\tjob_id\n")

    fixtures = (fixture, busy, boundary, full, partial, malformed)
    r_commands = []
    for case in fixtures:
        path = Path(case.env["SHIFT_TEST_R_CALLS"])
        if path.exists():
            r_commands.extend(path.read_text().splitlines())
    check("only unit-mocked preview/status R commands were invoked",
          bool(r_commands) and set(r_commands) <= {"preview", "status"})
    print(json.dumps(dict(status="passed", named_checks=len(CHECKS),
        local_mock_scheduler_calls=sum(case.count() for case in fixtures),
        actual_scheduler_calls=0, actual_R_processes=0,
        actual_prepare_executions=0, trial_executions=0, bootstrap_draws=0)))
