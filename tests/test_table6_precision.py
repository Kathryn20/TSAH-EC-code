"""Synthetic unit tests only. The original SHA-gated files are not fixtures."""
from pathlib import Path
from statistics import NormalDist
import sys
import unittest
sys.path.insert(0,str(Path(__file__).resolve().parents[1] / "development" / "pilots"))
import check_table6_precision as pr


def fixture():
    normal = NormalDist()
    rows = []
    for sc in ("H0", "H1"):
        tau = pr.TRUTH[1.] if sc=="H1" else 0.
        for m in ("planning_only","support"):
            for i in (1,2,3):
                ate = tau+(i-2)*.01
                rows.append(dict(method=m, setting_id="shift", scenario_id=sc, replicate_id=str(i),
                    M="155", x="42", execution_status="completed", decision_known="TRUE",
                    ci_available="TRUE", true_ate=str(tau), packet_id=sc+str(i),
                    final_fallback_used="FALSE", analysis_branch="hybrid", ate=str(ate), se=".05",
                    phi2=str(int(ate/.05>normal.inv_cdf(.95))),
                    p_one_sided=str(1-normal.cdf(ate/.05)),
                    ci_lower=str(ate-normal.inv_cdf(.975)*.05), ci_upper=str(ate+normal.inv_cdf(.975)*.05)))
    return rows


class PrecisionChecks(unittest.TestCase):
    def test_scales(self):
        r = pr.assess(fixture(),{"shift":1.},3)
        self.assertEqual(len(r),4)
        for row in r:
            self.assertAlmostEqual(row["empirical_sd_pp"],1.)
            self.assertAlmostEqual(row["mean_boot_se_pp"],5.)
            self.assertAlmostEqual(row["bias_pp"],0.)
            self.assertEqual(row["coverage_valid_pct"],100.)
            self.assertEqual(row["rejected"],3 if row["scenario"]=="H1" else 0)

    def test_bad_records(self):
        for key, value in [("true_ate","0.15"),("packet_id","unpaired"),("se","0"),
                           ("final_fallback_used","TRUE"),("ci_lower","99")]:
            rows = fixture()
            rows[-1][key]=value
            with self.assertRaises(ValueError):
                pr.assess(rows,{"shift":1.},3)
        with self.assertRaises(ValueError):
            pr.assess(fixture()[:-1],{"shift":1.},3)

    def test_missing_interval(self):
        rows = fixture()
        rows[0].update(ci_available="FALSE",final_fallback_used="TRUE",analysis_branch="cc_only")
        row = pr.assess(rows,{"shift":1.},3)[1]
        self.assertEqual((row["n_intervals"],row["n_cc_only"],row["n_unavailable"]),(2,1,1))


if __name__=="__main__":
    unittest.main()
