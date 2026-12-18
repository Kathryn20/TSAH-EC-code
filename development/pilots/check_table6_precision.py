"""Aggregate precision checks for the frozen R comparison (01/02), not a simulation.

From the PR #2 checkout (see README), run:
   python3 development/pilots/check_table6_precision.py F01 F02
Writes only a CSV table to stdout. Does not change any input or invoke R.
"""
from collections import defaultdict
from csv import DictWriter
import math
from pathlib import Path
from statistics import fmean, stdev
import sys
import argparse
from check_reported_tables import records, decision
from check_control_shortfalls import EXPORTS, digest, require, N, METHODS

TRUTH = {0: .15, .4: .149763313111138, 1: .149303265667809, 2: .148260504709188}


def assess(rows, levels, size=N):
    cells = defaultdict(dict)
    for r in rows:
        st, method, sc = r["setting_id"], r["method"], r["scenario_id"]
        if st not in levels or method not in METHODS:
            continue
        require(sc in ("H0","H1"), "Invalid scenario")
        s, i = levels[st], int(r["replicate_id"])
        cell = (s, sc, method)
        data = cells[cell]
        require(i not in data and 1<=i<=size, "Missing or duplicate ID")
        require(r["M"]=="155" and r["x"]=="42" and r["execution_status"]=="completed"
                and r["decision_known"]=="TRUE", "Invalid plan, status or decision")
        tau = 0. if sc=="H0" else TRUTH[s]
        require(abs(float(r["true_ate"])-tau) < 1.e-9, "Scenario-specific ATE mismatch")
        packet = r["packet_id"]
        require(packet not in ("", "NA"), "No pairing ID")
        valid = r["ci_available"]=="TRUE"
        require(r["ci_available"] in ("TRUE","FALSE"), "Unknown interval status")
        require(r["final_fallback_used"] in ("TRUE","FALSE"), "Unknown fallback status")
        cc_only = r["analysis_branch"]=="cc_only"
        require(r["analysis_branch"] in ("hybrid","cc_only"), "Unknown estimator")
        require(cc_only==(r["final_fallback_used"]=="TRUE"), "Inconsistent fallback flag")
        estimate = float(r["ate"])
        require(math.isfinite(estimate), "Point estimate missing; investigate before reporting")
        if valid:
            reject, lower, upper = decision(r,"ate")
            se, cover = float(r["se"]), int(lower<=tau<=upper)
        else:
            require(r["phi2"]=="0", "No interval but positive test")
            reject, se, cover = 0, None, None
        data[i] = (packet,estimate-tau,se,cover,cc_only,reject)
    result = []
    for s in levels.values():
        for sc in ("H0","H1"):
            pair = [cells[s,sc,m] for m in METHODS]
            require(all(len(d)==size for d in pair), "Incomplete roster")
            require(len(set(v[0] for v in pair[0].values()))==size, "Reused packet")
            require(all(v[0]==pair[1][i][0] for i,v in pair[0].items()), "Unpaired methods")
            for method, cell in zip(METHODS,pair):
                pop = list(cell.values())
                err = [v[1] for v in pop]
                ses = [v[2] for v in pop if v[2] is not None]
                require(len(ses)>1, "Not enough valid SEs")
                coverage = sum(v[3] for v in pop if v[3] is not None)/len(ses)
                result.append(dict(shift_sd=s, scenario=sc, method=method, n=len(pop),
                    truth=TRUTH[s] if sc=="H1" else 0, bias_pp=100*fmean(err),
                    mcse_bias_pp=100*stdev(err)/math.sqrt(size), empirical_sd_pp=100*stdev(err),
                    mean_boot_se_pp=100*fmean(ses), rms_boot_se_pp=100*math.sqrt(fmean(z*z for z in ses)),
                    rmse_pp=100*math.sqrt(fmean(z*z for z in err)), n_intervals=len(ses),
                    coverage_valid_pct=100*coverage, mcse_coverage_pp=100*math.sqrt(
                        coverage*(1-coverage)/len(ses)), n_unavailable=size-len(ses),
                    n_cc_only=sum(v[4] for v in pop), rejected=sum(v[5] for v in pop)))
    return result


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("dirs", type=Path, nargs=2)
    rows = []
    for folder, (sha, levels) in zip(args.parse_args().dirs, EXPORTS):
        path = folder / "method_records.csv"
        require(digest(path)==sha, "Wrong archive digest; do not edit the CSV")
        rows += assess(records(path),levels)
    writer = DictWriter(sys.stdout, fieldnames=rows[0], lineterminator="\n")
    writer.writeheader()
    writer.writerows(rows)


if __name__=="__main__":
    main()
