"""Independent checks of the exploratory decomposition, from the repository root."""
from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "development" / "pilots"))
import policy_decomposition as sim
import numpy as np
from scipy.optimize import minimize
from scipy.special import expit
from scipy.integrate import quad
from scipy.stats import beta
from check_manuscript import planning_grid, screening
from scipy.stats import betabinom


def check_ps_and_moments():
    rng = np.random.default_rng(1729)
    x = sim.cov(rng, 193)
    h = sim.cov(rng, 148)
    lab = rng.permutation(np.arange(len(x)) < sim.M)
    logits_x, logits_h, radius = sim.ps(x, h)
    design = np.vstack([x, h])
    design = np.c_[np.ones(len(design)), (design-design.mean(0))/design.std(0)]
    y = (np.arange(len(design)) < len(x)).astype(float)
    opt = minimize(lambda b: np.sum(np.logaddexp(0., design@b)-y*(design@b)),
                   np.zeros(7), jac=lambda b: design.T@(expit(design@b)-y),
                   method="BFGS", options={"gtol": 1.e-7})
    assert np.max(np.abs(opt.jac)) < 2e-6
    np.testing.assert_allclose(np.r_[logits_x, logits_h], design@opt.x, atol=1.e-6)
    manual = (np.min(np.abs(logits_h[:, None]-logits_x), axis=1) <= radius)
    manual &= (logits_h >= min(logits_x)) & (logits_h <= max(logits_x))
    np.testing.assert_array_equal(sim.screen(x,h)[0], np.where(manual)[0])
    ids = np.arange(len(h))
    obs = sim.outcome_moments(x, h, lab, ids, .15)
    w = np.exp((design@opt.x)[len(x):])
    w = np.clip(w, *np.quantile(w, [.01,.99]))
    eff = w.sum()**2/np.sum(w*w)
    a = min(.9, eff/(eff+38))
    pe = expit(x[lab]@sim.BETA+sim.E1)
    pc = expit(x[~lab]@sim.BETA+sim.C0)
    ph = expit(h@sim.BETA+sim.C0)
    err = pe.mean()-(1-a)*pc.mean()-a*np.average(ph, weights=w)-.15
    v = np.sum(pe*(1-pe))/155**2+(1-a)**2*np.sum(pc*(1-pc))/38**2
    v += a*a*np.sum(w*w*ph*(1-ph))/w.sum()**2
    np.testing.assert_allclose(obs[[1,5,6]], [38+eff, err, err**2+v], atol=1e-8)
    none = sim.outcome_moments(x, h, lab, np.array([], dtype=int), .15)
    assert none[1] == 38 and none[2] == none[3] == 1
    np.testing.assert_allclose(none[5], pe.mean()-pc.mean()-.15)
    np.testing.assert_array_equal(sim.valid(np.array([-.1, .1, 1., 2.1]),
                                   np.array([0., 2.]), .2), [False, True, False, False])


def check_prep():
    # Cross-check the beta-binomial identity against direct beta integration.
    m = 7
    a = np.arange(m+1)
    p = np.zeros((m+1, m+1))
    for s in a:
        for t in a:
            p[s, t] = quad(lambda u: beta.pdf(u, 37+s, 35+m-s)
                           *beta.cdf(u, 4.5+t, 5.5+m-t), 0., 1.)[0]
    direct = betabinom.pmf(a, m, 37, 35) @ (p >= .91) @ betabinom.pmf(a, m, 4.5, 5.5)
    np.testing.assert_allclose(planning_grid(m)[1, 36-21], direct, atol=1.e-10)


if __name__ == "__main__":
    check_ps_and_moments()
    check_prep()
    screening()
    a, _ = sim.one(0)
    b, _ = sim.one(0)
    np.testing.assert_array_equal(a, b)
    print("Numerical and design checks passed.")
