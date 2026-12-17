"""Cross-check original CSVs against the independent numerical review.

Usage: python3 development/pilots/check_reported_tables.py F01 F02 F03 F04
Each argument is a directory. Requires only Python 3.10+ standard library.
This is not the R archive verifier or the independent simulation engine.
"""
import argparse
import csv
import math
from collections import defaultdict
from pathlib import Path
from statistics import NormalDist, fmean, stdev

from check_control_shortfalls import EXPORTS, N, digest, require, review

# In order: main docs/table6/{primary,additional}_export.sha256,
# docs/supplementary/version.json and exports/.../aim2_validation_R4000/version.json
SHA = [item[0] for item in EXPORTS] + [
    "ca78605f74fd6a7b2c37336f6fa9c91ddfbf9ae868e7b0253f6c080d9c291433",
    "ecc36381e7b3a27ce9dca3e587ab35e69b8ec42ab30b285ee7281a96f9fe6daf",
]
DESIGN = ("validation_R4000_review.kOzeDK", "calibrated-design-62a01616b4daaebc",
          "candidate-2d3d32b16232d272")
SCENARIOS = ("H0", "H1")
METHODS = ("support", "matching", "planning_only", "rct_only")
STABLE = ("high", "moderate", "low")
SHIFTS = ("mild_baseline_shift", "x5_shift_025", "x5_shift_050")

# Each tuple is (reject, cover) for H0 followed by (reject, cover) for H1.
# The published RCT row is taken only from moderate overlap.
PRIMARY = {
    "high": [(111, 1894, 1806, 1894), (93, 1913, 1740, 1901), (107, 1893, 1814, 1895)],
    "moderate": [(116, 1905, 1749, 1915), (103, 1904, 1732, 1892),
                 (102, 1902, 1755, 1919), (98, 1888, 1681, 1897)],
    "low": [(88, 1893, 1730, 1894), (88, 1896, 1689, 1897), (94, 1901, 1701, 1895)],
}
SENSITIVITY = {
    "kappa_030": (107, 1903, 1696, 1891),
    "kappa_070": (96, 1905, 1710, 1898),
    "rho_min_025": (86, 1907, 1735, 1892),
    "no_truncation": (101, 1900, 1723, 1898),
    "omit_x5": (105, 1890, 1732, 1897),
    "historical_minus_020": (332, 1804, 1919, 1787),
    "historical_plus_020": (21, 1804, 1289, 1788),
}
# H0 support / plan-only, H1 support / plan-only, H1 paired discordances.
SHIFT_COUNTS = [(116, 102, 1749, 1755, 75, 81), (95, 101, 1734, 1708, 104, 78),
                (95, 109, 1731, 1666, 149, 84), (98, 111, 1675, 1383, 373, 81)]
# P and S shortfalls; below 90% in P and S; post-checkpoint CC majority in S.
BURDEN = [(14, 1, 0, 0, 0), (358, 142, 61, 27, 0),
          (1526, 83, 766, 27, 159), (2000, 426, 1999, 8, 1914)]


def matches(got, expected, label):
    if got != expected:
        raise ValueError(f"{label}: archive {got}, independent reference {expected}")


def records(path):
    with path.open(encoding="utf-8-sig", newline="") as stream:
        for row in csv.DictReader(stream):
            fields = ("validation_id", "frozen_design_id", "rule_id")
            matches(tuple(row[k] for k in fields), DESIGN, f"{path.name} design")
            require(row["test_only"] == "FALSE", "test row")
            yield row


def decision(row, field):
    """Recalculate both inference summaries; 95% Wald coverage is two-sided."""
    estimate, se = float(row[field]), float(row["se"])
    require(math.isfinite(estimate) and math.isfinite(se) and se > 0, "estimate/SE")
    reject = int(estimate / se > NormalDist().inv_cdf(.95))
    matches(int(row["phi2"]), reject, "one-sided test")
    matches(int(float(row["p_one_sided"]) < .05), reject, "p-value")
    critical = NormalDist().inv_cdf(.975)
    lo, hi = estimate - critical * se, estimate + critical * se
    require(abs(float(row["ci_lower"]) - lo) < 1e-9 and
            abs(float(row["ci_upper"]) - hi) < 1e-9, "95% interval")
    return reject, lo, hi


def fixed(sources):
    cells = defaultdict(dict)
    for index, source in enumerate(sources):
        for row in source:
            setting = row["sensitivity" if index == 2 else "setting_id"]
            allowed = (STABLE + SHIFTS[:1], SHIFTS[1:], SENSITIVITY)[index]
            require(setting in allowed, f"unexpected setting {setting}")
            method, sc = row["method"], row["scenario_id"]
            i = int(row["replicate_id"])
            key = setting, method, sc
            require(1 <= i <= N and i not in cells[key] and sc in SCENARIOS, str(key))
            require(row["execution_status"] == "completed" and row["ci_available"] == "TRUE"
                    and row["decision_known"] == "TRUE" and int(row["M"]) == 155
                    and int(row["x"]) == 42, f"fixed-input status {key}")
            reject, lo, hi = decision(row, "ate")
            tau = float(row["true_ate"])
            cells[key][i] = (reject, int(lo <= tau <= hi), float(row["ate"]) - tau,
                             row["packet_id"])
    expected = {(s, m, sc) for s in STABLE for sc in SCENARIOS for m in METHODS}
    expected |= {(s, m, sc) for s in SHIFTS for sc in SCENARIOS for m in METHODS[:3:2]}
    expected |= {(s, "support", sc) for s in SENSITIVITY for sc in SCENARIOS}
    require(set(cells) == expected and all(len(v) == N for v in cells.values()), "fixed roster")
    for setting, group in {**PRIMARY, **{k: [v] for k, v in SENSITIVITY.items()}}.items():
        for method, target in zip(METHODS, group):
            totals, stats = [], []
            for sc in SCENARIOS:
                rows = list(cells[setting, method, sc].values())
                totals.extend([sum(x[0] for x in rows), sum(x[1] for x in rows)])
                stats.extend([fmean(x[2] for x in rows), math.sqrt(fmean(x[2]**2 for x in rows))])
            matches(tuple(totals), target, f"{setting}/{method} reject, cover")
            print(setting, method, "reject/cover", totals, "bias/RMSE",
                  " ".join(f"{x:.4f}" for x in stats))
    for setting, target in zip(("moderate", *SHIFTS), SHIFT_COUNTS):
        counts = []
        for sc in SCENARIOS:
            s, p = (cells[setting, method, sc] for method in ("support", "planning_only"))
            require(all(s[i][3] == p[i][3] for i in s), "unpaired rejection indicators")
            counts.extend(sum(row[0] for row in v.values()) for v in (s, p))
        diff = [s[i][0] - p[i][0] for i in s]  # H1 only
        counts.extend([diff.count(1), diff.count(-1)])
        matches(tuple(counts), target, setting)
        print(setting, "H1 difference (MCSE), pp:",
              f"{100*fmean(diff):.2f} ({100*stdev(diff)/math.sqrt(N):.2f})")


def validation(rows):
    # Stage 2 not opening is a realized trial path, not a missing decision.
    groups = {sc: {} for sc in SCENARIOS}
    for r in rows:
        sc, i = r["scenario_id"], int(r["replicate_id"])
        require(sc in groups and 1 <= i <= 4000 and i not in groups[sc], "validation roster")
        require(r["status"] == "completed" and r["decision_status"] == "known" and
                r["phase"] == "validation" and int(r["n_s"]) == 70, "validation status")
        x = int(r["x"])
        require(0 <= x <= 70, "Stage 1 responses")
        m = 162 if x == 36 else (155 if 37 <= x <= 49 else 0)
        early, opened = int(x >= 50), int(m > 0)
        matches((int(r["stage1_positive"]), r["stage2_started"], int(r["n_e"])),
                (early, "TRUE" if opened else "FALSE", m), f"{sc}/{i} path")
        comparative = decision(r, "estimate")[0] if opened else 0
        nc = int(r["n_cc"])
        require(math.ceil(.1*m) <= nc <= m, f"{sc}/{i} controls")
        matches((int(r["stage2_positive"]), int(r["phi_pos"]), int(r["n_new"])),
                (comparative, early + comparative, 70 + m + nc), f"{sc}/{i} trial")
        groups[sc][i] = (opened, early, comparative, m, nc)
    for sc, expected in zip(SCENARIOS, [(714, 0, 29, 112140, 29917),
                                        (3641, 133, 3169, 565265, 147222)]):
        require(len(groups[sc]) == 4000, f"incomplete {sc}")
        totals = tuple(map(sum, zip(*groups[sc].values())))
        matches(totals, expected, sc)
        opened, early, compare, sizes, controls = totals
        print(sc, "overall", f"{early+compare}/4000", "comparative", f"{compare}/4000",
              "conditional", f"{compare}/{opened}", "mean N", 70+(sizes+controls)/4000,
              "reference", 70+2*sizes/4000)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directories", nargs=4, type=Path)
    folders = parser.parse_args().directories
    paths = [d / "method_records.csv" for d in folders[:3]]
    paths.append(folders[3] / "workflow" / "trial_records.csv")
    for path, sha in zip(paths, SHA):
        matches(digest(path), sha, f"{path}: SHA-256 (check the version; do not edit the CSV)")
    fixed([records(path) for path in paths[:3]])
    validation(records(paths[3]))
    keys = ("short_P", "short_S", "below90_P", "below90_S", "remaining_CC_majority_S")
    summaries = review(*folders[:2])
    for shift, expected in zip((0, .4, 1, 2), BURDEN):
        actual = tuple(summaries[shift][k] for k in keys)
        matches(actual, expected, f"{shift} SD: {keys}")
        print(shift, "SD:", summaries[shift])
    print("PASS: four digests, selected Table 5, 6, 7 and S2 checks and paired shortfalls.")


if __name__ == "__main__":
    main()
