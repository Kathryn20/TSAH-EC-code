"""Paired, descriptive Table 6 diagnostic (standard library only, Python >=3.10).

Run from the project root:
  python3 development/pilots/check_control_shortfalls.py FOLDER_01 FOLDER_02

Uses only the two unedited method_records.csv files. Does not simulate, update
the trial, or write to either directory. It uses the December paper's fixed H1
input, not the 1,200 timing runs or the validation cohort. See the review note.
"""
import argparse
import csv
import hashlib
import math
from collections import defaultdict
from pathlib import Path
from statistics import fmean, stdev

N, M = 2000, 155
METHODS = ("support", "planning_only")
# Frozen records identified in docs/table6/{primary,additional}_export.sha256
# at 12fea95, independent of the working branch. No silent version substitution.
EXPORTS = (
    ("de25070eb7ad2b62bcfb1962835a335ef6efd0894883ec8889fdf6e331446515",
     {"moderate": 0, "mild_baseline_shift": 0.4}),
    ("d6f4765c0a08411d039dd7ab65a84f9ee8ac57ad97723bc96f0fd62061fe6eb1",
     {"x5_shift_025": 1, "x5_shift_050": 2}),
)


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(path):
    sha = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            sha.update(chunk)
    return sha.hexdigest()


def selected(rows, levels, n=N):
    """No linkage across settings, exports or H0/H1. Reject incomplete pairs."""
    groups = {shift: defaultdict(dict) for shift in levels.values()}
    owners, designs = {}, set()
    for r in rows:
        setting, method = r["setting_id"], r["method"]
        if setting not in levels or method not in METHODS or r["scenario_id"] != "H1":
            continue
        shift, i = levels[setting], int(r["replicate_id"])
        label = f"{setting}/H1/{i}/{method}"
        pair = groups[shift][i]
        packet = r["packet_id"]
        require(packet not in ("", "NA") and
                owners.setdefault(packet, (shift, i)) == (shift, i), label + ": reused packet")
        require(method not in pair, label + ": duplicate")
        require(pair.setdefault("packet", packet) == packet, label + ": pairing")
        design = tuple(r[key] for key in ("validation_id", "frozen_design_id", "rule_id"))
        require(all(v not in ("", "NA") for v in design), label + ": design ID")
        designs.add(design)
        require(all(r[k] == v for k, v in {
            "execution_status": "completed", "test_only": "FALSE", "M": "155",
            "n_S": "70", "x": "42", "n_H": "300", "B": "1000", "B_boot": "1000",
            "analysis_branch": "hybrid", "final_fallback_used": "FALSE",
            "recruitment_evaluable": "TRUE", "decision_known": "TRUE",
        }.items()) and float(r["lambda"]) == .5, label + ": wrong study or branch")
        prediction, initial = float(r["planning_ess"]), int(r["n_cc_plan"])
        require(0 < prediction <= 300.000001 and
                initial == max(16, math.ceil(M - prediction)) and
                pair.setdefault("forecast", (prediction, initial)) == (prediction, initial),
                label + ": inconsistent initial plan")
        nc, ess = int(r["n_cc_final"]), float(r["final_ec_ess"])
        require(0 < ess <= 300.000001 and int(r["n_e_final"]) == M and
                initial <= nc <= M and int(r["topup_count"]) == nc - initial,
                label + ": invalid final enrollment or ESS")
        if method == "support":
            e, c = int(r["n_e_op"]), int(r["n_cc_op"])
            te, tc = 78, (initial + 1) // 2
            op = float(r["ess_op"])
            require((int(r["threshold_e"]), int(r["threshold_cc"])) == (te, tc) and
                    te <= e <= M and tc <= c <= initial and (e == te or c == tc)
                    and int(r["checkpoint_index"]) == e + c and 0 <= op <= 300.000001
                    and nc == max(initial, math.ceil(M - op)), label + ": checkpoint")
            pair["majority"] = nc - c > M - e
            pair["over_e"], pair["over_c"] = e - te, c - tc
        else:
            require(nc == initial, label + ": plan-only top-up")
        pair[method] = (nc, nc + ess)
    require(len(designs) == 1, "missing or mixed design")
    for shift, group in groups.items():
        require(set(group) == set(range(1, n+1)), f"{shift}: incomplete roster")
        require(all(set(METHODS) <= row.keys() for row in group.values()),
                f"{shift}: missing method")
    return groups, designs.pop()


def metrics(group):
    pairs = list(group.values())
    s, p = ([row[key][1] for row in pairs] for key in METHODS)
    delta = [(x < M) - (y < M) for x, y in zip(s, p)]
    inc = sorted(row["support"][0] - row["planning_only"][0] for row in pairs)
    positive = [v for v in inc if v > 0]
    beyond_e = sum(row["over_e"] > 0 for row in pairs)
    beyond_c = sum(row["over_c"] > 0 for row in pairs)
    return {
        "n": len(pairs),
        "short_P": sum(v < M for v in p), "short_S": sum(v < M for v in s),
        "below90_P": sum(v < .9*M for v in p), "below90_S": sum(v < .9*M for v in s),
        "mean_gap_P": fmean(max(M-v, 0) for v in p),
        "mean_gap_S": fmean(max(M-v, 0) for v in s),
        "P_only_short": delta.count(-1), "S_only_short": delta.count(1),
        "diff_pp": 100*fmean(delta), "paired_mcse_pp": 100*stdev(delta)/math.sqrt(len(delta)),
        "mean_extra_CC": fmean(inc), "p90_extra_CC": inc[math.ceil(.9*len(inc))-1],
        "remaining_CC_majority_S": sum(row["majority"] for row in pairs),
        "at_both_thresholds": len(pairs) - beyond_e - beyond_c,
        "above_E_threshold": beyond_e, "above_CC_threshold": beyond_c,
        "any_extra_CC": len(positive),
        "mean_extra_if_positive": fmean(positive) if positive else None,
        # Uncapped demand above a reserve, not shortfalls after imposing a cap.
        **{f"extra_gt_{b}": sum(x > b for x in inc) for b in (7, 10, 15, 18)},
    }


def review(primary, additional):
    rows, ids = {}, set()
    for folder, (sha, levels) in zip((primary, additional), EXPORTS):
        path = folder / "method_records.csv"
        require(digest(path) == sha, f"{path}: unexpected SHA-256; verify the export version")
        with path.open(encoding="utf-8-sig", newline="") as f:
            groups, design = selected(csv.DictReader(f), levels)
        ids.add(design)
        rows.update({k: metrics(v) for k, v in groups.items()})
    require(len(ids) == 1 and set(rows) == {0, .4, 1, 2}, "design or shift mismatch")
    return rows


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("primary", type=Path)
    parser.add_argument("additional", type=Path)
    args = parser.parse_args()
    for shift, result in review(args.primary, args.additional).items():
        print(f"Stage 2 shift: {shift} SD")
        for name, value in result.items():
            print(f"  {name}: {value:.6f}" if isinstance(value, float) else f"  {name}: {value}")
