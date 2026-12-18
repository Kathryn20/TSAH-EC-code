"""Check the worked example and emit aggregate post hoc H1 Table 6 diagnostics.

Run: python3 development/pilots/table6_recruitment.py F01 F02
F01 and F02 contain the frozen method_records.csv exports. The input files
stay outside the repository. This program does not simulate a budget cap.
"""
import argparse
import csv
import math
from pathlib import Path
import sys

from check_control_shortfalls import review, require
from check_reported_tables import records


def check_example(rows):
    """An illustration chosen for the recruitment path, not for the trial result."""
    cases = [r for r in rows if r["setting_id"] == "mild_baseline_shift"
             and r["scenario_id"] == "H1" and r["method"] == "support"
             and int(r["replicate_id"]) == 470]
    require(len(cases) == 1, "Expected one illustrative trial")
    r = cases[0]
    expected = dict(n_S=70, x=42, M=155, n_cc_plan=37, threshold_e=78, threshold_cc=19,
                    n_e_op=88, n_cc_op=19, n_e_lock=88, n_cc_lock=19, n_locked_ec=168,
                    n_cc_target_final=48, n_cc_final=48, n_e_final=155, topup_count=11,
                    remaining_cc_at_lock=29, N2=203)
    for k, val in expected.items():
        require(int(r[k]) == val, f"Example: {k}")
    for k, val in dict(planning_ess=118.57, ess_op=107.79, ess_lock=107.79,
                       final_ec_ess=139.14).items():
        require(math.isclose(float(r[k]), val, abs_tol=.005), f"Example: {k}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("primary", type=Path)
    parser.add_argument("additional", type=Path)
    args = parser.parse_args()
    # Verify file digests, pairing, arm thresholds, quotas and statuses first.
    summaries = review(args.primary, args.additional)
    check_example(records(args.primary / "method_records.csv"))
    writer = csv.DictWriter(sys.stdout, fieldnames=["shift_sd", *summaries[0]],
                            lineterminator="\n")
    writer.writeheader()
    for shift, summary in sorted(summaries.items()):
        writer.writerow(dict(shift_sd=shift, **summary))


if __name__ == "__main__":
    main()
