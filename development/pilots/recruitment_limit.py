"""Exploratory recruitment limits for policy_decomposition.py, not primary R runs.

From the repo root: python development/pilots/recruitment_limit.py RUN_DIR
Writes recruitment_limit.csv in RUN_DIR. No trial outcomes enter the choice.
"""
import argparse
import csv
import json
from pathlib import Path
import numpy as np

M, EXTRA = 155, 32
SHIFTS, TIMES = (0., .4, 1., 2.), (.30, .50, .70)


def capped(cell):
    """Choose an entire already-evaluated policy from one paired cell per ID."""
    p, lock, adaptive, fixed = cell.transpose(1, 0, 2)
    counts = cell[:, :, 0]
    plan = p[:, 0]
    if not (np.all(counts == np.floor(counts)) and np.all(counts >= 16)
            and np.all(counts <= M) and np.array_equal(plan, lock[:, 0])
            and np.all(adaptive[:, 0] >= plan)
            and np.array_equal(fixed[:, 0], np.minimum(M, plan + EXTRA))):
        raise ValueError("Expected P, L, T, A with the original paired control quotas")
    tied = adaptive[:, 0] == fixed[:, 0]
    if not np.array_equal(adaptive[tied], fixed[tied]):
        raise ValueError("Equal final quotas must reproduce the same policy records")
    # T and A share the prefix, selected IDs, remaining list construction and
    # refit. Exactly one of their quotas (or both) is the desired quota.
    binds = adaptive[:, 0] > plan + EXTRA
    return np.where(binds[:, None], fixed, adaptive)


def summarize(cell):
    n = len(cell)
    if n < 2 or cell.shape[1:] != (4, 7) or not np.isfinite(cell).all():
        raise ValueError("Expected at least two complete 4-policy replicates")
    proxy = cell[:, :, 1]
    if not (np.array_equal(cell[:, :, 2], proxy < M)
            and np.array_equal(cell[:, :, 3], proxy < .90*M)
            and np.all(cell[:, :, 6] > 0)):
        raise ValueError("Check the proxy, event definitions and squared errors")
    cap = capped(cell)
    plan, adaptive, fixed = cell[:, 0, 0], cell[:, 2], cell[:, 3]
    inc = adaptive[:, 0] - plan
    q90 = int(np.sort(inc)[(9*n + 9)//10 - 1])  # smallest r with >=90% at or below r
    row = dict(n=n, mean_add=inc.mean(), q90_add=q90, n_above_q90=int(sum(inc > q90)),
               n_above_32=int(sum(inc > EXTRA)), mean_add_limited=(cap[:, 0]-plan).mean())
    for name, x in (("adaptive", adaptive), ("limited", cap), ("fixed", fixed)):
        row["below_M_"+name] = int(x[:, 2].sum())
        row["below_90pct_M_"+name] = int(x[:, 3].sum())
        row["rmse_pp_"+name] = 100*np.sqrt(x[:, 6].mean())
    delta = cap[:, 2]-adaptive[:, 2]
    row.update(limited_only=int(sum(delta == 1)), adaptive_only=int(sum(delta == -1)),
               diff_pp=100*delta.mean(), mcse_pp=100*delta.std(ddof=1)/np.sqrt(n))
    return {k: round(float(v), 6) if isinstance(v, (float, np.floating)) else v
            for k, v in row.items()}


def rows(y):
    if y.ndim != 4 or y.shape[1:] != (12, 4, 7):
        raise ValueError("Expected the 12 paired cells from policy_decomposition.py")
    if np.any(y[:, :, 0, 0] != y[:, 0:1, 0, 0]):
        raise ValueError("Initial quotas must agree across cells within a replicate")
    for i, shift in enumerate(SHIFTS):
        for j, time in enumerate(TIMES):
            yield dict(shift_sd=shift, kappa=time, **summarize(y[:, 3*i+j]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run_dir", type=Path)
    d = parser.parse_args().run_dir
    run = json.loads((d/"run.json").read_text(encoding="utf8"))
    y = np.load(d/"records.npy", allow_pickle=False)
    if run["n"] != len(y) or run["seed"] != 93126741:
        parser.error("Run metadata does not match the paired experiment")
    table = list(rows(y))
    with (d/"recruitment_limit.csv").open("x", newline="", encoding="utf8") as stream:
        out = csv.DictWriter(stream, fieldnames=list(table[0]), lineterminator="\n")
        out.writeheader()
        out.writerows(table)


if __name__ == "__main__":
    main()
