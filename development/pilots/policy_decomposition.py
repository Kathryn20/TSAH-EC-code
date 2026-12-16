"""Paired lock/top-up decomposition. Synthetic, independent cross-check.

Run: python development/pilots/policy_decomposition.py NEW_DIR --replicates 4000 --jobs 6
Uses Python 3.12, NumPy, SciPy. No R runtime, trial data, bootstrap or efficacy
claims. Only the pre-bootstrap point estimator is evaluated. Stage 1 x=42 is
a fixed design input, not a conditioning event. Compare policies P, L, T and A:
P screens at completion, L screens at the checkpoint with unchanged quotas,
T uses L's checkpoint and IDs but may raise the CC quota; A adds 32 controls
at that same lock subject to the cap. All refit at the end.
"""
import argparse
import csv
import itertools
import json
import os
import platform
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

for name in ("OPENBLAS_NUM_THREADS", "OMP_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ[name] = "1"
import numpy as np
import scipy
from scipy.optimize import brentq
from scipy.special import expit
from scipy.stats import binom

SEED = 93126741
M, B, ns = 155, 1000, 70
BETA = np.array([.02, .12, -.15, -.02, .28, -.08])
SHIFTS = (0., .4, 1., 2.)
KAPPAS = (3, 5, 7)
recoveries = 0


def marginal(a):
    """Eight Bernoulli patterns and Gaussian quadrature for the linear predictor."""
    bits = np.array(list(itertools.product((0, 1), repeat=3)))
    p = np.array([.15, .5, .5])
    means = bits @ BETA[:3] - 5 * BETA[3]
    sd = np.linalg.norm(BETA[3:] * [.1, .25, .25])
    z, w = np.polynomial.hermite.hermgauss(40)
    return float(np.prod(np.where(bits, p, 1-p), axis=1) @
                 (expit(a+means[:, None]+z[None, :]*sd*np.sqrt(2)) @ w/np.sqrt(np.pi)))


C0, E1 = (brentq(lambda a: marginal(a)-risk, -2, 2) for risk in (.45, .60))
TRUTH = {s: marginal(E1+BETA[4]*.25*s)-marginal(C0+BETA[4]*.25*s) for s in SHIFTS}

# Baselines and optimized planning from the independent Python timing check.
# Refit standardized logistic coefficients by Newton iterations, retry with
# adjusted scores on non-convergence. No external LP separation diagnostic.
# Numerical failures are fatal, never dropped or silently replaced.
def cov(r,n,sh=False):
    X=np.empty((n,6))
    X[:,:3]=r.binomial(1,[.15,.2,.8] if sh else [.15,.50,.50],size=(n,3))
    X[:,3:]=r.normal([-5,1,2] if sh else [-5,0,0],[.1,.5,.5] if sh else [.1,.25,.25],size=(n,3))
    return X


def ps(X,H):
    nt=X.shape[0]; nh=H.shape[0]
    A=np.vstack((X,H))
    if (A.std(0)==0).any():
        raise ArithmeticError("constant source predictor")
    A=np.c_[np.ones(len(A)),(A-A.mean(0))/A.std(0)]
    if not np.isfinite(A).all() or np.linalg.matrix_rank(A) < 7:
        raise ArithmeticError("source model rank")
    D=A[:nt].sum(0)
    # Ordinary logistic fit. If not converged, try a Jeffreys-adjusted score.
    for bias_reduced in (False, True):
        beta=np.zeros(7)
        if bias_reduced:
            global recoveries
            recoveries+=1
        for i in range(120 if bias_reduced else 55):
            prob=expit(A@beta)
            v=prob*(1-prob)
            mat=(A.T*v)@A
            score=D-A.T@prob
            d=np.full(7,np.inf)
            try:
                if bias_reduced:
                    h=v*np.sum(np.linalg.solve(mat,A.T).T*A,axis=1)
                    score+=A.T@(h*(.5-prob))
                d=np.linalg.solve(mat,score)
            except np.linalg.LinAlgError:
                break
            if not np.isfinite(d).all():
                break
            beta+=d/max(1., np.max(abs(d))/2)
            if np.max(abs(d))<1e-8:
                break
        else:
            continue
        if np.isfinite(d).all() and np.max(abs(d))<1e-8:
            break
    else:
        raise ArithmeticError('source fit did not converge')
    z=A@beta
    c=.2*np.sqrt((z[:nt].var()*nt+z[nt:].var()*nh)/(nt+nh-2))
    return z[:nt],z[nt:],c


def valid(y,z,c):
    j=z.searchsorted(y)
    j=np.minimum(len(z)-1,j)
    return (y>=z[0])&(y<=z[-1])&(np.minimum(z[j]-y,y-z[j-1])<=c)


def ess(y):
    if len(y)==0:return 0.
    w=np.exp(y)
    w=np.clip(w,*np.quantile(w,[.01,.99]))
    return w.sum()**2/(w@w)


def planning(r,X,H,test):
    z,h,c=ps(X,H)
    sd=(z.var()*ns/r.chisquare(ns-1,B))**.5
    mu=z.mean()+sd/np.sqrt(ns)*r.normal(size=B)
    p=np.sort(mu[:,None]+sd[:,None]*r.normal(size=(B,M)),axis=1)
    h.sort()
    # Sorted historical scores: use prefix sums for contiguous qualified sets.
    lo=h.searchsorted(p[:,0])
    hi=h.searchsorted(p[:,-1],side="right")
    wt=np.exp(h)
    n=hi-lo
    if n.min()<=1:return np.median([ess(h[valid(h,t,c)]) for t in p])
    q=(n-1)*.01
    k=q.astype(int); frac=q-k
    a=lo+k
    b=hi-1-k
    lwt=wt[a]*(1-frac)+wt[np.minimum(a+1,hi-1)]*frac
    uwt=wt[b]*(1-frac)+wt[np.maximum(b-1,lo)]*frac
    def summ(order):
        S=np.r_[0.,(wt**order).cumsum()]
        return S[b]-S[a+1]+(k+1)*(lwt**order+uwt**order)
    alless=summ(1)**2/summ(2)
    # When gaps can exclude internal IDs, use explicit screening instead.
    holes=np.flatnonzero(np.diff(p,axis=1).max(1)>2*c)
    for i in holes:alless[i]=ess(h[valid(h,p[i],c)])
    if test:
        np.testing.assert_allclose(alless,[ess(h[valid(h,t,c)]) for t in p], rtol=1e-9, atol=1e-9)
    return np.median(alless)


def screen(Z, H):
    z, h, c = ps(Z, H)
    ids = np.flatnonzero(valid(h, np.sort(z), c))
    return ids, ess(h[ids])


def outcome_moments(Z, H, active, ids, tau, drift=0.):
    """Exact conditional mean and variance for the point RD, given X and labels."""
    nc = len(Z)-M
    assert active.dtype == bool and len(active) == len(Z) and active.sum() == M
    assert len(ids) == len(np.unique(ids))
    if len(ids):
        _, log_odds, _ = ps(Z, H[ids])
        weights = np.exp(log_odds)
        weights = np.clip(weights, *np.quantile(weights, [.01, .99]))
        weights /= weights.sum()
        eff = 1. / (weights @ weights)
        omega = min(eff/(nc+eff), .9)
    else:
        eff, omega, weights = 0., 0., np.zeros(0)
    a = np.r_[np.where(active, 1./M, -(1-omega)/nc), -omega*weights]
    p = expit(np.r_[Z@BETA + np.where(active, E1, C0), H[ids]@BETA + C0 + drift])
    assert abs(a.sum()) < 1e-10 and np.all(np.isfinite(p))
    error = a@p-tau
    var = (a*a)@(p*(1-p))
    assert var > 0
    return np.array([nc, nc+eff, float(nc+eff<M), float(nc+eff<.9*M),
                     max(M-nc-eff, 0), error, var+error**2])


def one(index):
    global recoveries
    recoveries = 0
    r = np.random.Generator(np.random.PCG64(np.random.SeedSequence([SEED, index])))
    X = cov(r, ns)
    nh = r.binomial(300, .5)
    H = np.r_[cov(r, nh), cov(r, 300-nh, True)]
    credit = planning(r, X, H, test=(index < 3))
    plan = max(16, int(np.ceil(M-credit)))
    initial = r.permutation(np.arange(M+plan) < M)
    ie, ic = np.flatnonzero(initial), np.flatnonzero(~initial)
    trial = cov(r, 2*M)
    # Independent continuous priorities couple the remaining lists at each time.
    priorities = r.random((len(KAPPAS), 2*M))
    records = []
    for shift in SHIFTS:
        Z = trial.copy()
        Z[:, 4] += .25*shift
        tau = TRUTH[shift]
        original = Z[:M+plan]
        end_ids, _ = screen(original, H)
        P = outcome_moments(original, H, initial, end_ids, tau)
        for pos, k in enumerate(KAPPAS):
            stop = 1 + max(ie[(k*M+9)//10-1], ic[(k*plan+9)//10-1])
            e, c = initial[:stop].sum(), (~initial[:stop]).sum()
            assert 10*e >= M*k and 10*c >= plan*k
            assert 10*(e-initial[stop-1]) < M*k or 10*(c-int(not initial[stop-1])) < plan*k
            lock_ids, oe = screen(Z[:stop], H)
            final = max(plan, int(np.ceil(M-oe)))
            assert plan <= final <= M
            L = outcome_moments(original, H, initial, lock_ids, tau)

            def finish(n):
                # The random relative order of the original suffix is uniform
                # given the stopping prefix. Merge new CC labels uniformly into
                # that suffix: all orderings of the remaining quotas are uniform.
                # If n == plan, no new labels are inserted.
                nleft = M+n-stop
                extra = n-plan
                suffix = np.zeros(nleft, dtype=bool)
                old_slots = np.ones(nleft, dtype=bool)
                if extra:
                    old_slots[np.argsort(priorities[pos, :nleft])[:extra]] = False
                suffix[old_slots] = initial[stop:]
                lab = np.r_[initial[:stop], suffix]
                assert (~lab).sum() == n and lab.sum() == M
                return outcome_moments(Z[:M+n], H, lab, lock_ids, tau)
            T = finish(final)
            if final == plan:
                np.testing.assert_array_equal(T, L)
            # Fixed increment is a retrospective budget benchmark. Chosen from
            # the earlier independent R experiment at 1 SD, kappa=.50, not here.
            A = finish(min(M, plan+32))
            if final == plan+32:
                np.testing.assert_array_equal(T, A)
            records.append(np.vstack((P, L, T, A)))
    return np.stack(records), recoveries


def summarize(out, y):
    policies = "PLTA"
    metrics = ("mean_cc", "mean_proxy", "shortfall_pct", "large_gap_pct",
               "mean_gap", "bias_pp", "rmse_pp")
    with (out/"policies.csv").open("x", newline="") as f:
        w = csv.writer(f)
        w.writerow(["shift_sd", "kappa", "replicates", "contrast"] +
                   [x for m in metrics for x in [m, "mcse_"+m]])
        for j, (shift, k) in enumerate(itertools.product(SHIFTS, KAPPAS)):
            data = y[:, j] * [1, 1, 100, 100, 1, 100, 10000]
            m = data.mean(axis=0)
            influence = data - m
            m[:, -1] = np.sqrt(m[:, -1])
            influence[:, :, -1] /= 2*m[:, -1]
            for code in list(policies)+["L-P", "T-L", "T-P", "T-A"]:
                vec = np.zeros(4)
                vec[policies.index(code[0])] = 1
                if "-" in code:
                    vec[policies.index(code[-1])] = -1
                se = (vec@influence).std(axis=0, ddof=1)/np.sqrt(len(data))
                w.writerow([shift, k/10, len(data), code] +
                           list(np.column_stack([vec@m, se]).ravel()))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    parser.add_argument("--replicates", default=4000, type=int)
    parser.add_argument("--jobs", default=1, type=int)
    args = parser.parse_args()
    if args.replicates < 2 or args.jobs < 1 or not __debug__:
        parser.error("At least 2 replicates, 1 job and enabled assertions required.")
    args.out.mkdir(parents=True, exist_ok=False)
    with ProcessPoolExecutor(max_workers=args.jobs) as pool:
        pairs = list(pool.map(one, range(args.replicates), chunksize=8))
    y = np.stack([x for x, _ in pairs])
    assert y.shape == (args.replicates, 12, 4, 7) and np.isfinite(y).all()
    assert np.all(y[:, :, 2, 0] >= y[:, :, 1, 0])
    np.testing.assert_array_equal(y[:, :, 0, 0], y[:, :, 1, 0])
    np.testing.assert_array_equal(y[:, :, 3, 0], np.minimum(M, y[:, :, 0, 0]+32))
    for j in range(0, 12, 3):
        np.testing.assert_array_equal(y[:, j, 0], y[:, j+1, 0])
        np.testing.assert_array_equal(y[:, j, 0], y[:, j+2, 0])
    np.save(args.out/"records.npy", y, allow_pickle=False)
    summarize(args.out, y)
    meta = dict(n=len(y), jobs=args.jobs, seed=SEED, beta0=C0, betaT=E1-C0, ate=TRUTH,
                python=platform.python_version(), numpy=np.__version__, scipy=scipy.__version__,
                adjusted_fits=sum(n for _, n in pairs), fixed_increment_capped=int(
                    (y[:, 0, 0, 0]+32 > M).sum()), max_plan=float(y[:, 0, 0, 0].max()),
                reference_probabilities={p: dict(early=binom.sf(49, 70, p),
                    open=binom.cdf(49, 70, p)-binom.cdf(35, 70, p))
                    for p in (.45, .6, .65)})
    print(json.dumps(meta, indent=2))
    (args.out/"run.json").write_text(json.dumps(meta, indent=2)+"\n", encoding="utf8")


if __name__ == "__main__":
    main()
