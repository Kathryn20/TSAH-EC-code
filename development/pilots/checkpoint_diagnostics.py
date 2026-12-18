"""Post hoc checks on the paired synthetic paths in policy_decomposition.py.

From the repository root, with each output directory new:
  python development/pilots/policy_decomposition.py BASE --replicates 4000 --jobs 4
  python development/pilots/checkpoint_diagnostics.py BASE OUT --jobs 4

Integrates outcome risk, never simulates responses or estimates power.
Does not read patient data, call R or change the archived analysis.
"""
import argparse
import csv
import hashlib
import itertools
import json
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
from unittest.mock import patch

import policy_decomposition as base  # sets BLAS threads before numpy import
import numpy as np
from scipy.optimize import brentq
from scipy.special import expit

ORIGINAL = base.outcome_moments
SLOPES = (.07, .50)  # log odds per baseline SD of X5; original vs illustrative
POLICIES = ("P", "L", "T", "A")


def risks(slope, nodes=48):
    """Change the prognostic slope, with marginal 0.45/0.60 at zero shift only."""
    b = base.BETA.copy()
    b[4] = slope / .25
    bits = np.array(list(itertools.product((0, 1), repeat=3)))
    prob = np.array([.15, .5, .5])
    mass = np.prod(np.where(bits, prob, 1 - prob), axis=1)
    loc = bits @ b[:3] - 5*b[3]
    sd = np.linalg.norm(b[3:] * [.10, .25, .25])
    roots, weights = np.polynomial.hermite.hermgauss(nodes)

    def marginal(a):
        eta = a + loc[:, None] + np.sqrt(2.)*sd*roots
        return float(mass @ (expit(eta) @ weights) / np.sqrt(np.pi))

    c, e = (brentq(lambda a: marginal(a)-p, -5, 5, xtol=1e-14) for p in (.45, .60))
    truth = {s: [marginal(c+s*slope), marginal(e+s*slope)] for s in base.SHIFTS}
    return b, c, e, truth


MODELS = {b: risks(b) for b in SLOPES}
SHIFT = {v: s for s, v in base.TRUTH.items()}


def measure(Z, H, active, ids, tau, drift=0.):
    """Extend the seven original measures without changing any draws or quotas."""
    old = ORIGINAL(Z, H, active, ids, tau, drift)
    if drift != 0 or not len(ids):
        raise ValueError("This diagnostic needs usable ECs and no historical drift.")
    hist = H[ids]
    _, logits, _ = base.ps(Z, hist)
    w = np.exp(logits)
    w = np.clip(w, *np.quantile(w, [.01, .99]))
    w /= w.sum()
    nc = len(Z)-base.M
    ess = 1 / (w @ w)
    if not np.isclose(nc+ess, old[1], rtol=1e-11):
        raise ValueError("Inconsistent ESS")
    omega = min(.9, ess/(ess+nc))
    # R/design/source_ps.R prototype_balance uses unweighted population variances.
    scale = np.sqrt((Z.var(0) + hist.var(0))/2)
    if np.any(scale == 0):
        raise ValueError("Degenerate SMD scale")
    smd = abs(Z.mean(0) - w@hist)/scale
    shift = SHIFT[tau]
    extra = [omega, *smd]
    # Evaluate both the hybrid estimator and the within-path CC-only comparator.
    # Use the *same* E and CC patients, not a second equal-allocation RCT.
    for b, c, e, truth in MODELS.values():
        pc, pe = truth[shift]
        zeta = Z@b
        hp = expit(hist@b+c)
        cp = expit(zeta[~active]+c)
        hbar, cbar = w@hp, cp.mean()
        hvar = (w*w) @ (hp*(1-hp))
        cvar = np.sum(cp*(1-cp))/nc**2
        for a, target in ((c, 0.), (e, pe-pc)):
            ep = expit(zeta[active]+a)
            evar = np.sum(ep*(1-ep))/base.M**2
            for mix in (omega, 0.):
                error = ep.mean() - (1-mix)*cbar - mix*hbar - target
                mse = error**2 + evar + (1-mix)**2*cvar + mix**2*hvar
                extra.extend((error, mse))
    # omega, six SMDs, then (model, null/alternative, hybrid/CC, bias/MSE).
    if max(abs(extra[11]-old[5]), abs(extra[12]-old[6])) > 1e-11:
        raise ValueError("Independent risk calculation disagrees with S6")
    return np.r_[old, extra]


def one(i):
    # Scope the hook to this process and replicate; restore on failure.
    with patch.object(base, "outcome_moments", measure):
        return base.one(i)


def mcse(v):
    return np.std(v, ddof=1) / np.sqrt(len(v))


def rmse_terms(loss):
    mean = np.mean(loss)
    return 100*np.sqrt(mean), 50*(loss-mean)/np.sqrt(mean)


def reports(x):
    balance, timing, stress = [], [], []
    for j, s in enumerate(base.SHIFTS):
        endpoints = []
        for k, decile in enumerate(base.KAPPAS):
            cell = x[:, 3*j+k]
            t = cell[:, 2]
            met = t[:, 1] >= base.M
            z = t[:, 8:14]
            d = z.max(1)
            row = dict(shift_sd=s, kappa=decile/10, n=len(t), met=int(met.sum()),
                       mean_omega=t[:, 7].mean(), d50=np.median(d), d90=np.quantile(d, .9),
                       x5_median=np.median(z[:, 4]), x5_p90=np.quantile(z[:, 4], .9),
                       d_gt10=int((d>.1).sum()), met_d_gt10=int((d[met]>.1).sum()),
                       met_d_gt20=int((d[met]>.2).sum()), met_x5_gt10=int((z[met, 4]>.1).sum()))
            balance.append(row)
            endpoints.append((t[:, 2], *rmse_terms(t[:, 6])))
            for m, slope in enumerate(SLOPES):
                _, c, e, truth = MODELS[slope]
                pc, pe = truth[s]
                for a, scenario in enumerate(("H0", "H1")):
                    for u, label in enumerate(POLICIES):
                        data = cell[:, u, 14:].reshape(-1, 2, 2, 2, 2)[:, m, a]
                        err, loss = data[:, 0].T
                        ccerr, ccloss = data[:, 1].T
                        rm, infl = rmse_terms(loss)
                        cc_rm, cc_infl = rmse_terms(ccloss)
                        stress.append(dict(shift_sd=s, kappa=decile/10, policy=label, n=len(t),
                            log_odds_per_sd=slope, scenario=scenario, intercept=c,
                            treatment_log_odds=(e-c)*a, p_c=pc, p_e=pe if a else pc,
                            true_rd=(pe-pc)*a, bias_pp=100*err.mean(), bias_se_pp=100*mcse(err),
                            rmse_pp=rm, rmse_se_pp=mcse(infl), cc_bias_pp=100*ccerr.mean(),
                            cc_rmse_pp=cc_rm, delta_bias_pp=100*(err-ccerr).mean(),
                            delta_bias_se_pp=100*mcse(err-ccerr), delta_rmse_pp=rm-cc_rm,
                            delta_rmse_se_pp=mcse(infl-cc_infl)))
        t0, t1, t2 = endpoints
        timing.append(dict(shift_sd=s, n=len(x), below30_pct=100*t0[0].mean(),
            below50_pct=100*t1[0].mean(), below70_pct=100*t2[0].mean(),
            rmse30_pp=t0[1], rmse50_pp=t1[1], rmse70_pp=t2[1],
            difference_pp=t2[1]-t0[1], paired_se_pp=mcse(t2[2]-t0[2]),
            below_difference_pp=100*(t2[0]-t0[0]).mean(),
            below_paired_se_pp=100*mcse(t2[0]-t0[0])))
    return dict(balance=balance, timing=timing, prognosis=stress)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--jobs", type=int, default=1)
    args = parser.parse_args()
    if args.jobs < 1 or args.out.exists() or not __debug__:
        parser.error("Provide a new output directory, enable assertions and use positive --jobs.")
    src = args.reference / "records.npy"
    ref = np.load(src, allow_pickle=False)
    if ref.shape != (4000, 12, 4, 7):
        parser.error("Require the 4,000 paired synthetic paths.")
    with ProcessPoolExecutor(max_workers=args.jobs) as pool:
        runs = list(pool.map(one, range(len(ref)), chunksize=8))
    x = np.stack([row for row, _ in runs])
    np.testing.assert_array_equal(x[:, :, :, :7], ref)
    if not np.isfinite(x).all() or sum(n for _, n in runs):
        raise ValueError("Nonfinite or recovered fit; check before interpretation.")
    tables = reports(x)
    args.out.mkdir(parents=True, exist_ok=False)
    for name, rows in tables.items():
        with (args.out / (name+".csv")).open("x", encoding="utf8", newline="") as f:
            writer = csv.DictWriter(f, fieldnames=rows[0], lineterminator="\n")
            writer.writeheader()
            for row in rows:
                writer.writerow({k: format(v, ".12g") if isinstance(v, float) else v
                                 for k, v in row.items()})
    print(json.dumps(dict(records_sha256=hashlib.sha256(src.read_bytes()).hexdigest(),
                          n=len(ref), fits_recovered=0, all_original_measures_equal=True)))


if __name__ == "__main__":
    main()
