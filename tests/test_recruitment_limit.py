"""Run from the repository root. No archived data or simulation required."""
import sys
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]/"development"/"pilots"))
from recruitment_limit import capped, rows, summarize


def fixture():
    x = np.zeros((10, 4, 7))
    x[:, :, 0] = [40, 40, 40, 72]
    x[:, 2, 0] += [0, 1, 2, 3, 4, 5, 6, 7, 32, 40]
    x[:, :, 1] = 155
    x[:, :, 6] = .0025
    x[-1, 3] = [72, 139.5, 1, 0, 15.5, .03, .003]
    return x


class RecruitmentLimit(unittest.TestCase):
    def test_selects_the_entire_record_and_handles_ties(self):
        x = fixture()
        actual = capped(x)
        np.testing.assert_array_equal(actual[:-1], x[:-1, 2])
        np.testing.assert_array_equal(actual[-1], x[-1, 3])
        row = summarize(x)
        self.assertEqual((row["q90_add"], row["n_above_q90"], row["n_above_32"]), (32, 1, 1))
        self.assertEqual((row["below_M_limited"], row["below_90pct_M_limited"]), (1, 0))
        self.assertEqual((row["diff_pp"], row["mcse_pp"]), (10., 10.))
        self.assertAlmostEqual(row["rmse_pp_limited"], 100*np.sqrt(.00255), places=6)

    def test_absolute_maximum_and_nonmultiple_of_ten(self):
        x = fixture()[:9]
        x[-1, :, 0] = [140, 140, 155, 155]
        self.assertEqual(summarize(x)["q90_add"], 15)
        self.assertEqual(summarize(x)["n_above_32"], 0)

    def test_bad_inputs(self):
        for col, policy, value in [(0, 1, 45), (0, 2, 39), (0, 3, 73),
                                   (2, 3, 1), (6, 3, np.nan)]:
            x = fixture()
            x[0, policy, col] = value
            with self.assertRaises(ValueError):
                summarize(x)
        x = fixture()
        x[-2, 3, 6] += .0001
        with self.assertRaises(ValueError):
            summarize(x)

    def test_order_and_pairing(self):
        y = np.repeat(fixture()[:, None], 12, axis=1)
        cells = list(rows(y))
        self.assertEqual(len(cells), 12)
        self.assertEqual((cells[7]["shift_sd"], cells[7]["kappa"]), (1., .5))
        y[0, 7, 0, 0] += 1
        with self.assertRaises(ValueError):
            list(rows(y))


if __name__ == "__main__":
    unittest.main()
