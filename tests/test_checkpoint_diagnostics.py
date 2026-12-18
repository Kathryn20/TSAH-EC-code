"""Independent checks for the paired diagnostics. No access to saved R files."""
from pathlib import Path
import sys
import unittest
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "development" / "pilots"))
import checkpoint_diagnostics as diag
import numpy as np
from scipy.integrate import quad
from scipy.special import expit
from scipy.stats import norm
from itertools import product


class Diagnostics(unittest.TestCase):
    def test_population(self):
        # Independent integration of the mixture of normals on the linear predictor.
        for slope in diag.SLOPES:
            b, c, e, truth = diag.MODELS[slope]
            self.assertAlmostEqual(b[4]*.25, slope)
            self.assertAlmostEqual(truth[0][0], .45)
            self.assertAlmostEqual(truth[0][1], .60)
            for s, risks in truth.items():
                for intercept, wanted in zip((c,e), risks):
                    val = 0.
                    for x, y, z in product([0,1], repeat=3):
                        mu = intercept + .02*x + .12*y - .15*z + .1 + slope*s
                        sd = np.sqrt(.002**2 + slope**2 + .02**2)
                        p = quad(lambda u: expit(mu + u*sd)*norm.pdf(u), -10, 10,
                                 epsabs=1.e-13, epsrel=1.e-13)[0]
                        val += (.15 if x else .85)*.25*p
                    self.assertAlmostEqual(wanted, val, places=11)

    def test_pairing_and_moments(self):
        x = []
        for i in [2, 15, 19, 101]:
            before = diag.base.one(i)[0]
            after = diag.one(i)[0]
            self.assertIs(diag.base.outcome_moments, diag.ORIGINAL)
            np.testing.assert_array_equal(after[:,:,:7], before)
            np.testing.assert_allclose(after[:,:,6], after[:,:,19], atol=1e-13)
            self.assertTrue(np.all((after[:,:,7]>0) & (after[:,:,7]<=.9)))
            x.append(after)
        rows = diag.reports(np.stack(x))
        self.assertEqual([len(rows[k]) for k in ("balance","timing","prognosis")], [12,4,192])
        self.assertTrue(all(0<=r["met_d_gt20"]<=r["met_d_gt10"]<=r["met"]<=r["n"]
                            for r in rows["balance"]))
        key = lambda r: (r["shift_sd"], r["kappa"], r["log_odds_per_sd"], r["policy"])
        null = {key(r):r for r in rows["prognosis"] if r["scenario"]=="H0"}
        alt = {key(r):r for r in rows["prognosis"] if r["scenario"]=="H1"}
        self.assertEqual(len(null), 96)
        self.assertEqual(null.keys(), alt.keys())
        for cell, h0 in null.items():
            h1 = alt[cell]
            self.assertAlmostEqual(h0["delta_bias_pp"],h1["delta_bias_pp"])
            self.assertAlmostEqual(h0["true_rd"],0.)

    def test_stronger_effect_from_coefficients(self):
        # Verify the second outcome model independently via the original coefficient code.
        from unittest.mock import patch
        p = diag.base
        rng = np.random.default_rng(17)
        z = p.cov(rng, 223)
        z[:,4] += .25
        h = p.cov(rng, 186)
        ids = np.arange(len(h))
        lab = rng.permutation(np.arange(len(z))<155)
        ans = diag.measure(z,h,lab,ids,p.TRUTH[1.])
        b,c,e,truth = diag.MODELS[.5]
        target = truth[1][1]-truth[1][0]
        for j, exp_intercept in enumerate([c,e]):
            with patch.multiple(p,BETA=b,C0=c,E1=exp_intercept):
                hyb = diag.ORIGINAL(z,h,lab,ids,j*target)
                cc = diag.ORIGINAL(z,h,lab,ids[:0],j*target)
            np.testing.assert_allclose(ans[22+4*j:26+4*j], np.r_[hyb[5:],cc[5:]], atol=1e-13)
        with self.assertRaises(ValueError):
            diag.measure(z,h,lab,ids[:0],p.TRUTH[1.])

    def test_paired_mcse(self):
        r = np.array([.003,.001,.006,.002,.004])
        rm, inf = diag.rmse_terms(r)
        self.assertAlmostEqual(rm, 100*np.sqrt(r.mean()))
        self.assertAlmostEqual(diag.mcse(inf-inf),0.)
        self.assertAlmostEqual(diag.mcse(inf), 100*diag.mcse(r)/(2*np.sqrt(r.mean())))


if __name__ == "__main__":
    unittest.main()
