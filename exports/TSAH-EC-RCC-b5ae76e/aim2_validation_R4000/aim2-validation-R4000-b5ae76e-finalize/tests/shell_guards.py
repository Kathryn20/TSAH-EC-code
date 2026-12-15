# Stop-before-R shell checks using private synthetic scheduler environment.
from pathlib import Path
import os, subprocess, tempfile, sys

root = Path(sys.argv[1]).resolve()
with tempfile.TemporaryDirectory(prefix="finalize-shell-unit-", dir="/private/tmp") as work:
    work = Path(work)
    bin_dir = work / "bin"
    bin_dir.mkdir()
    for name, text in {
        "sha256sum": '#!/bin/sh\nexec /usr/bin/shasum -a 256 "$@"\n',
        "sinfo": "#!/bin/sh\nexit 92\n",
        "sbatch": "#!/bin/sh\nexit 93\n",
    }.items():
        path = bin_dir / name
        path.write_text(text)
        path.chmod(0o700)
    env = os.environ.copy()
    env["PATH"] = str(bin_dir) + os.pathsep + env["PATH"]
    env.pop("SLURM_JOB_ID", None)
    cmd = ["bash", str(root / "finalize_on_compute.sh")]
    r = subprocess.run(cmd, env=env, text=True, capture_output=True)
    assert r.returncode != 0 and "compute-node allocation" in r.stderr
    env["SLURM_JOB_ID"] = "synthetic-unit-not-a-job"
    env["SLURM_MEM_PER_NODE"] = "1024"
    r = subprocess.run(cmd, env=env, text=True, capture_output=True)
    assert r.returncode != 0 and "32G compute allocation" in r.stderr
    env["SLURM_MEM_PER_NODE"] = "32768"
    review = work / "review"
    review.mkdir()
    (review / "validation_plan.rds").write_text("unit fixture, not a scientific plan")
    workflow = review / "workflow"
    workflow.mkdir()
    r = subprocess.run(cmd + [str(review)], env=env, text=True, capture_output=True)
    assert r.returncode != 0 and not list(review.glob("finalize_attempt.*"))
    workflow.rmdir()
    lock = review / "prepare_finalization.lock"
    lock.mkdir()
    owner = lock / "owner"
    owner.write_text("foreign-unit-owner")
    r = subprocess.run(cmd + [str(review)], env=env, text=True, capture_output=True)
    assert r.returncode != 0 and "existing finalization lock" in r.stderr
    assert owner.read_text() == "foreign-unit-owner"
    assert not list(review.glob("finalize_attempt.*"))
print("PASS: no allocation, low memory, existing workflow and foreign lock stop before R.")
print("Actual scientific/RNG execution and Slurm submissions: 0.")
