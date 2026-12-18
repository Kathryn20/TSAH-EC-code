"""Verify the supplementary policy results; no new simulations or primary R files.

Run after policy_decomposition.py from the repository root:
    python development/pilots/check_policy_pairs.py ../policy-4000

The 4,000 synthetic pairs per cell concern point estimation, not validation
or power. Timing-table arithmetic below uses printed summaries from the
separate 1,200-trial study, not observations from the policy experiment.
"""
import argparse
import csv
import json
from pathlib import Path

import numpy as np
from scipy.stats import beta

from recruitment_limit import capped, rows


def require(condition, message):
    if not condition:
        raise ValueError(message)


def discordance(left, right):
    """Counts in order: neither below M, right only, left only, both."""
    return np.bincount((2 * left[:, 2] + right[:, 2]).astype(int), minlength=4)


def check_pairs(folder):
    meta = json.loads((folder / "run.json").read_text(encoding="utf8"))
    require((meta["n"], meta["seed"]) == (4000, 93126741), "Wrong run or seed")
    y = np.load(folder / "records.npy", allow_pickle=False)
    require(y.shape == (4000, 12, 4, 7), "Expected 4000 complete paired IDs")
    ref = Path(__file__).resolve().parents[2] / "docs/code_usage/recruitment_limit.csv"
    with ref.open(newline="", encoding="utf8") as f:
        expected = list(csv.DictReader(f))
    require(len(expected) == 12, "Expected all 12 reference cells")
    for actual, saved in zip(rows(y), expected, strict=True):
        require(actual.keys() == saved.keys(), "Reference columns differ")
        for k, v in actual.items():
            require(abs(v - float(saved[k])) <= 1e-6,
                    f"Shift {actual['shift_sd']}, time {actual['kappa']}: {k} differs")
        if (actual["shift_sd"], actual["kappa"]) != (1, .5):
            continue
        # Same cell order as recruitment_limit.rows; the metadata above are checked.
        cell = y[:, 7]
        adaptive, fixed = cell[:, 2], cell[:, 3]
        limited = capped(cell)
        for left, right, name, target in (
            (fixed, adaptive, "fixed vs adaptive", [3546, 69, 293, 92]),
            (limited, adaptive, "limited vs adaptive", [3546, 0, 293, 161]),
            (limited, fixed, "limited vs fixed", [3546, 0, 69, 385]),
        ):
            counts = discordance(left, right)
            np.testing.assert_array_equal(counts, target)
            print(name, "(neither, right only, left only, both):", counts.tolist())
        means = [a[:, 0].mean() for a in (adaptive, fixed, limited)]
        np.testing.assert_allclose(means, [68.46075, 69.43375, 62.953], atol=1e-8, rtol=0)
        print("Mean CC (adaptive, fixed, limited):", means)
    print("All 12 cells match recruitment_limit.csv.")


def check_printed_examples():
    # Round-off bounds using the published means (3 decimals) for the 50% look.
    for shift, below, gap, expected in [(1, 55, .528, 11.5), (2, 253, .893, 4.2)]:
        bounds = (gap + np.array([-.0005, .0005])) * 1200 / below
        require(np.all(np.round(bounds, 1) == expected), "Gap not robust to rounding")
        print(f"At {shift} SD: mean gap among trials below 155 is about {expected}.")
    # Within one fixed database: 2 criteria, 3 times, 4 shifts; not a joint event.
    k = np.arange(400)
    upper = beta.isf(.05 / 24, k + 1, 400 - k)
    np.testing.assert_array_equal(k[upper <= .10], np.arange(24))
    print("Upper limits (%) for 23 and 24 events in 400:", (100 * upper[23:25]).round(2))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    check_pairs(parser.parse_args().folder)
    check_printed_examples()
