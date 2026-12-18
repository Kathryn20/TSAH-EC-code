"""Small artificial pairs; no private data, network or scientific dependencies."""
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "development" / "pilots"))
import check_control_shortfalls as audit
import check_reported_tables as tables


def example():
    base = dict(setting_id="moderate", scenario_id="H1", validation_id="v",
                frozen_design_id="f", rule_id="r", execution_status="completed",
                test_only="FALSE", M="155", n_S="70", x="42", n_H="300",
                B="1000", B_boot="1000", analysis_branch="hybrid",
                final_fallback_used="FALSE", recruitment_evaluable="TRUE",
                decision_known="TRUE", planning_ess="115", n_cc_plan="40",
                n_e_final="155", threshold_e="78", threshold_cc="20",
                n_e_op="78", n_cc_op="20", checkpoint_index="98")
    base["lambda"] = "0.5"
    data = []
    # Respect the strict inequalities at 155 and 139.5. A 77:77 tie is not a majority.
    for i, (plan_ess, final, final_ess) in enumerate(
            [(85, 98, 57), (115, 97, 42.5), (115, 40, 115), (114, 40, 98)], 1):
        pair = dict(base, packet_id=f"p{i}", replicate_id=str(i))
        data.append(dict(pair, method="support", n_cc_final=str(final),
                         final_ec_ess=str(final_ess), ess_op=str(155-final),
                         topup_count=str(final-40)))
        data.append(dict(pair, method="planning_only", n_cc_final="40",
                         final_ec_ess=str(plan_ess), topup_count="0"))
    return data


class Check(unittest.TestCase):
    def test_rejection_is_one_sided_coverage_is_two_sided(self):
        # z = 1.8 rejects at a one-sided .05 but a two-sided 95% CI includes zero.
        row = dict(ate=".09", se=".05", phi2="1", p_one_sided=".035930319",
                   ci_lower="-.007998199227", ci_upper=".187998199227")
        reject, lo, hi = tables.decision(row, "ate")
        self.assertEqual(reject, 1)
        self.assertLess(lo, 0)
        self.assertGreater(hi, 0)
        for field, bad in [("phi2", "0"), ("se", "0"), ("ci_lower", "0.01"),
                           ("p_one_sided", "0.07")]:
            with self.assertRaises(ValueError):
                tables.decision(dict(row, **{field: bad}), "ate")

    def test_bad_gate_or_incomplete_validation(self):
        r = dict(scenario_id="H0", replicate_id="1", status="completed",
                 decision_status="known", phase="validation", n_s="70",
                 x="50", n_e="0", n_cc="0", n_new="70", stage2_started="FALSE",
                 stage1_positive="1", stage2_positive="0", phi_pos="1")
        with self.assertRaisesRegex(ValueError, "incomplete H0"):
            tables.validation([r])
        with self.assertRaisesRegex(ValueError, "path"):
            tables.validation([dict(r, x="36")])
        with self.assertRaisesRegex(ValueError, "trial"):
            tables.validation([dict(r, phi_pos="0")])

    def test_direction_and_boundaries(self):
        groups, _ = audit.selected(reversed(example()), {"moderate": 0}, n=4)
        m = audit.metrics(groups[0])
        self.assertEqual((m["short_P"], m["short_S"]), (2, 2))
        self.assertEqual((m["below90_P"], m["below90_S"]), (1, 1))
        self.assertEqual((m["P_only_short"], m["S_only_short"]), (1, 1))
        self.assertEqual(m["remaining_CC_majority_S"], 1)
        self.assertEqual(m["mean_gap_P"], 31/4)
        self.assertEqual(m["mean_gap_S"], 32.5/4)
        self.assertEqual(m["p90_extra_CC"], 58)
        self.assertEqual(m["diff_pp"], 0)
        self.assertAlmostEqual(m["paired_mcse_pp"], 100 / 6**.5)

    def test_reserves_and_thresholds(self):
        data = example()
        for r, extra, e, c in zip(data[::2], (7, 10, 15, 18),
                                  (78, 78, 79, 83), (21, 20, 20, 20)):
            r.update(n_e_op=str(e), n_cc_op=str(c), checkpoint_index=str(e+c),
                     n_cc_final=str(40+extra), topup_count=str(extra), ess_op=str(115-extra))
        groups, _ = audit.selected(data, {"moderate": 0}, n=4)
        m = audit.metrics(groups[0])
        self.assertEqual([m[f"extra_gt_{b}"] for b in (7,10,15,18)], [3,2,1,0])
        self.assertEqual(m["any_extra_CC"], 4)
        self.assertEqual(m["mean_extra_if_positive"], 12.5)
        self.assertEqual((m["above_E_threshold"], m["above_CC_threshold"],
                          m["at_both_thresholds"]), (2,1,1))
        data[0].update(n_e_op="79", checkpoint_index="100")
        with self.assertRaisesRegex(ValueError, "checkpoint"):
            audit.selected(data, {"moderate": 0}, n=4)

    def test_zero_demand(self):
        for_zero = example()
        for r in for_zero[::2]:
            r.update(n_cc_final="40", topup_count="0", ess_op="115")
        groups, _ = audit.selected(for_zero, {"moderate": 0}, n=4)
        m = audit.metrics(groups[0])
        self.assertEqual(m["any_extra_CC"], 0)
        self.assertIsNone(m["mean_extra_if_positive"])
        self.assertEqual(m["p90_extra_CC"], 0)

    def test_invalid_records(self):
        for field, bad in (("final_ec_ess", "nan"), ("final_fallback_used", "TRUE"),
                           ("rule_id", "new"), ("packet_id", "p3"), ("n_cc_op", "19"),
                           ("n_cc_final", "99"), ("test_only", "TRUE"), ("M", "152"),
                           ("planning_ess", "115.01"), ("ess_op", "120")):
            with self.subTest(field=field):
                data = example()
                data[0][field] = bad
                with self.assertRaises(ValueError):
                    audit.selected(data, {"moderate": 0}, n=4)

    def test_roster_and_hash(self):
        data = example()
        for broken in (data[1:], data[2:], data + data[:1]):
            with self.assertRaises(ValueError):
                audit.selected(broken, {"moderate": 0}, n=4)
        with TemporaryDirectory() as d:
            folder = Path(d)
            (folder / "method_records.csv").touch()
            with self.assertRaisesRegex(ValueError, "SHA-256"):
                audit.review(folder, folder)


if __name__ == "__main__":
    unittest.main()
