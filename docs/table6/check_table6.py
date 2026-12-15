#!/usr/bin/env python3
"""Verify the December 7 Table 6 from two archived Aim 1 exports, without R."""
import argparse
import csv
import math
import re
from collections import defaultdict
from pathlib import Path
from statistics import mean, stdev

HERE = Path(__file__).resolve().parent
N = 2000
LEVELS = {"moderate": 0.0, "mild_baseline_shift": 0.10,
          "x5_shift_025": 0.25, "x5_shift_050": 0.50}
METHODS = ("support", "planning_only")
EXPECTED = dict(n_S="70", x="42", M="155", n_H="300", B="1000", B_boot="1000",
                alpha_star="0.05", test_only="FALSE", M_source="validated_aim2",
                validation_status="passing", calibration_status="calibrated")


def check(ok, reason):
    if not ok:
        raise ValueError(reason)


def rows(path):
    with path.open(encoding="utf-8-sig", newline="") as stream:
        yield from csv.DictReader(stream)


def index(path, keys):
    result = {}
    for r in rows(path):
        k = (float(r["x5_stage2_mean"]),) + tuple(r[f] for f in keys)
        check(k not in result, f"Duplicate row {k} in {path.name}")
        result[k] = r
    return result


def close(a, b, name):
    check(math.isclose(float(a), float(b), abs_tol=1e-9, rel_tol=1e-12),
          f"{name}: {a} differs from {b}")


def validate_record(r, truth, label):
    def require(ok, condition):
        check(ok, f"{label}: {condition}")

    require(r["execution_status"] == "completed" and r["analysis_branch"] == "hybrid",
            "execution or analysis branch")
    for key in ("estimate_available", "ci_available", "decision_known", "recruitment_evaluable"):
        require(r[key] == "TRUE", key)
    for key in ("final_cc_only", "final_fallback_used", "unresolved", "data_or_software_error"):
        require(r[key] == "FALSE", key)
    for key in ("true_p_c", "true_p_e", "true_ate"):
        close(r[key], truth[key], f"{label}: {key}")
    p = float(r["p_one_sided"])
    phi = int(r["phi2"])
    require(0 <= p <= 1 and phi == int(p < 0.05), "one-sided rejection")
    planned = float(r["planning_ess"])
    initial = int(r["n_cc_plan"])
    final = int(r["n_cc_final"])
    require(initial == max(16, math.ceil(155 - planned)), "initial CC target")
    op = None
    if r["method"] == "support":
        op = float(r["ess_op"])
        require(r["operational_status"] == "available" and op >= 0, "operational ESS")
        require(int(r["threshold_e"]) == 78 and int(r["threshold_cc"]) == (initial+1)//2,
                "checkpoint fraction")
        require(final == min(155, max(initial, int(r["n_cc_op"]), math.ceil(155-op))),
                "checkpoint recruitment")
    else:
        require(r["operational_applicable"] == "FALSE" and final == initial, "plan-only target")
    require(final == int(r["n_cc_target_final"]) and int(r["topup_count"]) == final-initial,
            "final CC count or top-up")
    require(int(r["n_e_final"]) == 155 and int(r["N2"]) == 155+final, "Stage 2 size")
    saving = 100 * (310 - (155 + final)) / 310
    close(r["saving_pct_vs_rct"], saving, label)
    ess = float(r["final_ec_ess"])
    require(math.isfinite(ess) and ess > 0, "final ESS")
    return dict(phi=phi, plan=planned, initial=initial, op=op, cc=final,
                saving=saving, ess=ess, info=final+ess)


def collect(directory, settings, counts, truth, pairs, packets, designs):
    tasks = {}
    for t in rows(directory / "task_status.csv"):
        key = t["task_id"]
        settings_id = t["setting_id"]
        check(key not in tasks and t["status"] == "completed", key)
        check(t["packet_id"] not in packets, f"Duplicate packet {key}")
        packets.add(t["packet_id"])
        check(all(t[k] == v for k, v in EXPECTED.items()), f"Metadata {key}")
        tasks[key] = (t, set(t["expected_methods"].split("|")))
        if settings_id in settings:
            check(t["lambda"] == "0.5" and t["scenario_id"] in ("H0", "H1"), key)
            if "stage2_x5_mean" in t:
                close(t["stage2_x5_mean"], LEVELS[settings_id], key)
    count = 0
    for r in rows(directory / "method_records.csv"):
        count += 1
        tid, method = r["task_id"], r["method"]
        t, remaining = tasks[tid]
        check(method in remaining, f"Duplicate or unexpected method {tid} {method}")
        remaining.remove(method)
        check(all(t[k] == r[k] for k in t.keys() & r.keys()), f"Method/task mismatch {tid}")
        check(r["execution_status"] == "completed", tid)
        if r["setting_id"] not in settings or method not in METHODS:
            continue
        key = LEVELS[r["setting_id"]], r["scenario_id"]
        designs.add((r["validation_id"], r["frozen_design_id"], r["rule_id"]))
        rep = int(r["replicate_id"])
        pair = pairs[key][rep]
        check(method not in pair and pair.setdefault("id", r["packet_id"]) == r["packet_id"],
              f"Pair mismatch {tid}")
        pair[method] = validate_record(r, truth[key], f"{tid}/{method}")
    check((len(tasks), count) == counts and not any(s for t, s in tasks.values()),
          f"Incomplete export {directory}")


def summarize(pairs, tables, truth):
    comparison = index(tables / "x5_shift_comparison.csv", ["scenario_id", "method"])
    paired = index(tables / "x5_shift_paired.csv", ["scenario_id"])
    check(set(pairs) == set(paired) == set(truth) and len(pairs) == 8 and len(comparison) == 16,
          "Scenario grid")
    data, intervals = defaultdict(list), []
    for mu in LEVELS.values():
        for scenario in ("H0", "H1"):
            key = mu, scenario
            group = pairs[key]
            check(set(group) == set(range(1, N+1)), f"Replicate grid {key}")
            for pair in group.values():
                for k in ("plan", "initial"):
                    check(pair["support"][k] == pair["planning_only"][k], f"Shared {k} {key}")
            for i, method in enumerate(METHODS):
                a = [pair[method] for pair in group.values()]
                ref = comparison[key + (method,)]
                check(int(ref["R_completed"]) == N and int(ref["final_cc_only_n"]) == 0, key)
                p = sum(r["phi"] for r in a) / N
                se = 100 * math.sqrt(p * (1-p) / N)
                close(100*p, ref["rejection_pct"], key)
                close(se, ref["rejection_mcse_pp"], key)
                data[(8 if scenario == "H0" else 10) + i].append(f"{100*p:.2f} ({se:.2f})")
                for k, col in (("plan", "mean_planning_ess"), ("cc", "mean_n_cc_final"),
                               ("ess", "mean_final_ess"), ("op", "mean_ess_op")):
                    if not (i and k == "op"):
                        close(mean(r[k] for r in a), ref[col], (key, method, col))
                if scenario == "H1":
                    fields = [(2+i, "cc"), (4+i, "saving"), (6+i, "info")]
                    if i == 0:
                        fields += [(0, "plan"), (1, "op")]
                    for pos, k in fields:
                        value = mean(r[k] for r in a)
                        data[pos].append(f"{value:.2f}" if k == "saving" else f"{value:.1f}")
            diffs = [100 * (r["support"]["phi"] - r["planning_only"]["phi"])
                     for r in group.values()]
            d, se = mean(diffs), stdev(diffs)/math.sqrt(N)
            check(int(paired[key]["paired_packets"]) == N, key)
            close(d, paired[key]["mean_rejection_diff_pp"], key)
            close(se, paired[key]["mcse_rejection_diff_pp"], key)
            if scenario == "H1":
                data[12].append(f"{d:.2f}")
                if mu > 0:
                    intervals.append(f"[{d-1.96*se:.2f}, {d+1.96*se:.2f}]")
    return [data[i] for i in range(13)], intervals


def verify_tex(path, grid, intervals, ate):
    lines = [s.strip() for s in path.read_text(encoding="utf-8").splitlines()
             if not s.lstrip().startswith("%")]
    cells = []
    for line in lines:
        columns = [c.strip() for c in line.removesuffix(r"\\").split("&")]
        if len(columns) == 6 and columns[1] in {"Support", "Plan-only", "Both", "Difference"}:
            cells.append([c.replace(r"\(", "").replace(r"\)", "") for c in columns[2:]])
    check(len(cells) == len(grid), "Expected 13 rows in the December 7 table")
    for i, (observed, expected) in enumerate(zip(cells, grid), 1):
        check(observed == expected, f"Table row {i}: {observed} vs calculated {expected}")
    note = next(s for s in lines if s.startswith("Note."))
    check(re.findall(r"\[-?\d+\.\d+, -?\d+\.\d+\]", note) == intervals, "Paired intervals")
    check(ate in note and "2,000 replicates" in note and "support minus plan-only" in note,
          "ATE, denominator or difference direction in note")
    print("PASS: 52 cells (including 16 MCSEs), three intervals and ATE range match the TeX.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("primary", type=Path)
    parser.add_argument("additional", type=Path)
    parser.add_argument("--tex", type=Path, help="December 7 baseline-shift TeX table fragment")
    args = parser.parse_args()
    truth = index(HERE / "planning/true_ate_reference.csv", ["scenario_id"])
    pairs, packets, designs = defaultdict(lambda: defaultdict(dict)), set(), set()
    collect(args.primary, list(LEVELS)[:2], (16000, 56000), truth, pairs, packets, designs)
    collect(args.additional, list(LEVELS)[2:], (8000, 16000), truth, pairs, packets, designs)
    check(len(designs) == 1, "Mixed validated designs")
    grid, intervals = summarize(pairs, args.additional / "tables", truth)
    values = [float(r["true_ate"]) for (_, scen), r in truth.items() if scen == "H1"]
    ate = f"{min(values):.4f} to {max(values):.4f}"
    print("PASS: 16,000 pairs, 32,000 evaluable analyses, zero CC-only fallbacks.")
    labels = ["Plan both", "Operational support", "CC support", "CC plan-only", "Saving support",
              "Saving plan-only", "Info support", "Info plan-only", "H0 support", "H0 plan-only",
              "H1 support", "H1 plan-only", "Paired power diff"]
    print("Metric | 0 | 0.4 SD | 1 SD | 2 SD")
    for label, row in zip(labels, grid):
        print(" | ".join([label] + row))
    print("95% paired MC intervals in pp (nonzero shifts):", *intervals)
    print("H1 true ATE:", ate)
    if args.tex:
        verify_tex(args.tex, grid, intervals, ate)


if __name__ == "__main__":
    main()
