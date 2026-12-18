"""Check every row in Tables S9-S12 of the supplementary diagnostics. No R outcomes needed."""
import csv
import re
import unittest
from pathlib import Path
from scipy.stats import beta

ROOT = Path(__file__).resolve().parents[1]
TEX = (ROOT/"docs/code_usage/diagnostics/table_rows.tex").read_text(encoding="utf8")
SHIFTS = ("0", "0.4", "1", "2")


def records(path):
    with (ROOT/path).open(encoding="utf8", newline="") as inp:
        return list(csv.DictReader(inp))


def rows(label):
    body = TEX.split(r"\label{tab:"+label+"}")[1].split(r"\end{tabular*}")[0]
    out = []
    for line in body.split(r"\midrule",1)[1].splitlines():
        if re.match(r"^(?:[012]|P[159]0|\s+&)",line) and "&" in line:
            vals = re.findall(r"[+-]?(?:\d+(?:\.\d+)?)",line.replace(",",""))
            out.append([float(x) for x in vals])
    return out


def rounded(r,names,d=3):
    return [round(float(r[name]),d) for name in names.split()]


class Preview(unittest.TestCase):
    def test_timing(self):
        values = records("docs/code_usage/diagnostics/timing.csv")
        self.assertEqual(len(values),4)
        expected = [[float(r["shift_sd"])] + rounded(r,"below30_pct below50_pct below70_pct "
                    "rmse30_pp rmse50_pp rmse70_pp") + rounded(r,"difference_pp",4)
                    + rounded(r,"paired_se_pp",5) for r in values]
        self.assertEqual(rows("timingaccuracy"), expected)

    def test_balance(self):
        group = [r for r in records("docs/code_usage/diagnostics/balance.csv") if r["kappa"]=="0.5"]
        self.assertEqual(len(group),4)
        expected = []
        for r in group:
            met, unbal = int(r["met"]), int(r["met_d_gt10"])
            expected.append([float(r["shift_sd"])] + rounded(r,"mean_omega d50 d90 x5_median")
                            + [met, unbal, round(100*unbal/met,2)])
        self.assertEqual(rows("weightbalance"),expected)
        self.assertEqual(group[2]["met_x5_gt10"],"1589")

    def test_model(self):
        group = {(r["scenario"],r["shift_sd"],r["log_odds_per_sd"]):r
                 for r in records("docs/code_usage/diagnostics/prognosis.csv")
                 if r["kappa"]=="0.5" and r["policy"]=="T"}
        expected = []
        for case in ("H0","H1"):
            for s in SHIFTS:
                a,b = group[case,s,"0.07"],group[case,s,"0.5"]
                expected.append([float(s)]+rounded(a,"bias_pp rmse_pp")+rounded(b,
                    "bias_pp rmse_pp cc_bias_pp cc_rmse_pp delta_bias_pp delta_bias_se_pp"))
        self.assertEqual(rows("stronger"),expected)

    def test_database(self):
        data = records("development/planner/example.csv")
        expected = []
        for pool in ("P10","P50","P90"):
            for time in ("0.3","0.5","0.7"):
                cells = [r for r in data if r["context"]=="post" and r["pool"]==pool
                         and r["kappa"]==time and r["shift_SD"]!="2"]
                self.assertEqual(len(cells),3)
                row = [int(pool[1:])] if time=="0.3" else []
                row.append(round(float(time)*100))
                for key in ("n_short","n_over"):
                    c = max(int(r[key]) for r in cells)
                    row.extend([c, round(100*beta.isf(.05/24,c+1,400-c),2)])
                expected.append(row)
        self.assertEqual(rows("boundcheck"),expected)
        labels = re.findall(r"& (Yes|No)\\",TEX)
        self.assertEqual(labels,["Yes" if max(r[-3],r[-1])<=10 else "No" for r in expected])


if __name__=="__main__":
    unittest.main()
