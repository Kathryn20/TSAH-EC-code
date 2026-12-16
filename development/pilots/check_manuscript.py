"""Independent arithmetic checks and illustrative timing screen.
Run from repository root: python development/pilots/check_manuscript.py
No author efficacy records, outcome resimulation or bootstrap calibration.
"""
import csv
import os
from pathlib import Path

for name in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ[name] = "1"
import numpy as np
from scipy.special import betaln, gammaln, ndtri
from scipy.stats import beta, binom, betabinom

X = np.arange(21, 50)
ETA = np.arange(90, 100)/100.
THETA = np.array([.50, .60, .70, .80])


def planning_grid(m):
    # Experimental posterior has integer shapes x+s+1, m-s+71-x.
    # Its tail at u equals Pr{Bin(m+71,u) <= x+s}. Integrating u over
    # the control beta posterior gives a beta-binomial CDF for each t.
    t = np.arange(m+1)
    n = m+71
    j = np.arange(n+1)[:, None]
    a, b = t+4.5, m-t+5.5
    pmf = np.exp(gammaln(n+1)-gammaln(j+1)-gammaln(n-j+1)
                 + betaln(j+a, n-j+b)-betaln(a, b))
    np.testing.assert_allclose(pmf.sum(axis=0), 1., atol=1e-10, rtol=0)
    pop = np.cumsum(pmf, axis=0)
    pc = betabinom.pmf(t, m, 4.5, 5.5)
    pe = betabinom.pmf(t, m, X[:, None]+1, 71-X[:, None])
    # Integrate over t first, then over s.
    given = np.array([(pop >= eta) @ pc for eta in ETA])
    return np.sum(given[:, X[:, None]+t] * pe, axis=-1)


def reference(m):
    freq = np.arange(m+1)/m
    v = freq*(1-freq)/m
    reject = (freq[:, None]-freq > ndtri(.95)*np.sqrt(v[:, None]+v))
    probs = binom.pmf(np.arange(m+1), m, np.array([.45, .60])[:, None])
    return probs @ reject @ probs[0]


def mapping():
    prep = np.zeros((201, len(ETA), len(X)))
    rejection = np.zeros((201, 2))
    for m in range(101, 201):
        prep[m] = planning_grid(m)
        rejection[m] = reference(m)
    risks = np.array([.45, .60])
    early = binom.sf(49, 70, risks)
    weights = binom.pmf(X[:, None], 70, risks)
    for lower in range(101, 201):
        meets = prep[lower:, :, None, :] >= THETA[:, None]
        rules = np.where(meets.any(axis=0), lower + meets.argmax(axis=0), 0)
        seen, passed = set(), []
        for (i, j) in np.ndindex((len(ETA), len(THETA))):
            r = rules[i, j]
            if tuple(r) in seen:
                continue
            seen.add(tuple(r))
            pi = early + np.sum(weights*rejection[r], axis=0)
            if early[0] <= .05 and pi[0] <= .10 and pi[1] >= .80:
                passed.append((ETA[i], THETA[j], r.copy(), pi))
        if passed:
            break
    assert lower == 155 and len(seen) == 35 and len(passed) == 2
    print("First feasible lower grid limit / maps / passing:", lower, len(seen), len(passed))
    for (eta, theta, rule, pi), ep, size in zip(passed, (.91, .92), (162, 181)):
        assert (eta, theta) == (ep, .5)
        np.testing.assert_array_equal(rule, np.where(X < 36, 0, np.where(X == 36, size, 155)))
        print("Thresholds; nonzero targets start at x=36; reference probabilities:",
              eta, theta, rule[X>=36].tolist(), pi)
    print("At m=155,162, PreP(x=35,36,37) for eta=.91:", prep[[155, 162], 1, 14:17])
    assert np.max(prep[155:, 1, 14]) < .5 and np.max(prep[155:162, 1, 15]) < .5
    print("H0,H1 exact early, open, randomized-only mean N:",
          early, weights[X>=36].sum(axis=0), 70+2*passed[0][2]@weights)
    for k, n in [(29, 4000), (3302, 4000), (29, 714), (3169, 3641)]:
        print(f"Reported {k}/{n}: rate and two-sided 95% MC bounds (%)",
              100*np.array([k/n, beta.ppf(.025, k, n-k+1), beta.isf(.025, k+1, n-k)]))


def screening():
    # Compare nested grids but use the same family of 24 bounds per pool.
    # Not simultaneous across historical pools, not policy validation.
    with Path("development/planner/example.csv").open(newline="") as f:
        rows = [v for v in csv.DictReader(f) if v["context"] == "post"]
    assert len(rows) == 36
    for pool in ("P10", "P50", "P90"):
        kept = []
        for time in (.30, .50, .70):
            by_shift = {float(v["shift_SD"]): v for v in rows
                        if v["pool"] == pool and float(v["kappa"]) == time}
            assert set(by_shift) == {0, .4, 1, 2}
            hi = []
            for s in sorted(by_shift):
                v = by_shift[s]
                assert int(v["n_with_remaining"]) == int(v["replicates"]) == 400
                counts = np.array([int(v["n_short"]), int(v["n_over"])])
                assert np.all((counts >= 0) & (counts <= 400))
                hi.append([1 if c == 400 else beta.isf(.05/24, c+1, 400-c) for c in counts])
            core, stress = np.max(hi[:3], axis=0), np.max(hi, axis=0)
            print(pool, time, "upper % (0, .4, 1 SD); including 2 SD:", core*100, stress*100)
            if max(core) <= .10:
                kept.append(time)
            assert max(stress) > .10
        assert kept == {"P10": [], "P50": [.5], "P90": [.5, .7]}[pool]


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Enable assertions for these checks.")
    mapping()
    screening()
