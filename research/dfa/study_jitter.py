"""Blind spot 3 (REPORT.md section 5.11): a LATE beat followed by its
compensating short one (long-short pair, e.g. 475 + 378 ms at a median of
427 ms: R-peak detection jitter of the strap) passes the normal test because
each beat is inside TAU_MIN = 0.15 and is not caught by the short-long pair
rule of SPEC.md 4.4.1. In a very regular RR (SD of a few ms, common while
running at a steady moderate pace) ONE such pair inside the 120 s window
drags alpha1 from ~0.8 to ~0.3 (observed in a real 110 min run).

Candidate (SPEC.md 4.4.1, PAIR_LS_ENABLED): the same rule mirrored, with the
same td = tol(m, TAU_DIP) and the same mean test, no new constant.

Protocol: the false-alarm budget of study_ectopic.py, fixed before looking:
flags per 1000 CLEAN beats may rise by at most +0.5 and the share of clean
windows shown may not fall by more than 0.5 percentage points. Clean windows
of both scenarios (dev seeds 1800000+, held seeds 1850000+) with the rule off
and on. Then the benefit: late pairs injected at 1-3 % of the beats
(lateness U(0.08, 0.16)) into the held scenario and into a "regular" one
(SD 0.5-1.5 % of RR, the regime of the real run), seeds 1900000+.
Writes results/jitter.txt.
"""

import sys

import dfa_ref as D
import gen as G
import numpy as np
from common import Out, fmt_table, pmap
from study_artifacts import FROZEN, alpha, run_flags, win
from study_ectopic import HDR, line, silent
from study_lowhr import GATE_PCT, GATE_RUN, N_MIN, summarize

OFF = dict(PAIR_LS_ON=False)
ON = dict(PAIR_LS_ON=True)
FA_BUDGET = 0.5
SHOWN_BUDGET = 0.5


def inject_late(rng, rr, rate_pct, lateness):
    """Late beat + compensating short beat; truth marks both beats."""
    rr = np.array(rr, float).copy()
    truth = np.zeros(len(rr), int)
    n_ev = int(round(rate_pct / 100.0 * len(rr) / 2))
    free = list(range(12, len(rr) - 2))
    for _ in range(n_ev):
        if not free:
            break
        i = free[int(rng.integers(0, len(free)))]
        free = [j for j in free if abs(j - i) > 3]
        p = rng.uniform(*lateness)
        s0, s1 = rr[i], rr[i + 1]
        rr[i] = s0 * (1.0 + p)
        rr[i + 1] = s1 - s0 * p
        truth[i : i + 2] = 1
    return rr, truth


def trial(args):
    seed, scn, rate, pk = args
    rng = np.random.default_rng(seed)
    sc = G.scenario(rng, "dev" if scn == "dev" else "held")
    if scn == "regular":
        sc["sd_frac"] = float(rng.uniform(0.005, 0.015))
        sc["hr"] = float(rng.uniform(120, 170))
        sc["rsa"] = 0.0
        sc["kind"] = "steady"
    rr = G.make_rr(
        rng,
        182,
        sc["hr"],
        sc["alpha"],
        sc["sd_frac"],
        sc["kind"],
        sc["rsa"],
        sc["resp"],
    )
    if rate:
        raw, truth = inject_late(rng, rr, rate, (0.08, 0.16))
    else:
        raw, truth = rr, np.zeros(len(rr), int)
    vals, flags, rflags = D.correct_series(raw, D.Params(**dict(FROZEN, **pk)))
    r = dict(hr=sc["hr"], kind=sc["kind"])
    i0, xd = win(vals)
    fw = flags[i0:] != 0
    r["n"] = len(xd)
    r["art"] = 100.0 * fw.mean() if len(fw) else 100.0
    r["run"] = run_flags(fw)
    r["shown"] = bool(r["n"] >= N_MIN and r["art"] < GATE_PCT and r["run"] <= GATE_RUN)
    r["clean"] = alpha(win(rr)[1])
    r["alpha"] = alpha(xd)
    m = np.arange(len(truth)) >= 10
    t = truth[m] == 1
    f = rflags[m] != 0
    r["tp"], r["fn"] = int((t & f).sum()), int((t & ~f).sum())
    r["fp"], r["tn"] = int((~t & f).sum()), int((~t & ~f).sum())
    return r


def run(scn, rate, pk, n, seed0):
    return pmap(trial, [(seed0 + 1000 * rate + k, scn, rate, pk) for k in range(n)])


def main(n=400):
    out = Out("jitter")
    out("# Long-short pair rule (R-peak jitter) study")
    out("")
    out("### Clean windows: false-alarm budget (rule off vs on)")
    tab, ok = [], True
    for scn, seed0 in (("dev", 1800000), ("held", 1850000), ("regular", 1870000)):
        cl = {
            lab: summarize(run(scn, 0, pk, 3 * n, seed0))
            for lab, pk in (("off", OFF), ("on", ON))
        }
        d_fa = cl["on"]["fa"] - cl["off"]["fa"]
        d_sh = cl["on"]["shown"] - cl["off"]["shown"]
        ok = ok and d_fa <= FA_BUDGET and d_sh >= -SHOWN_BUDGET
        for lab, c in cl.items():
            tab.append(
                [
                    f"{scn} {lab}",
                    c["n"],
                    f"{c['shown']:.1f}",
                    f"{c['fa']:.2f}",
                    f"{c['rmse']:.4f}",
                ]
            )
        tab.append([f"{scn} delta", "", f"{d_sh:+.1f}", f"{d_fa:+.2f}", ""])
    for ln in fmt_table(
        ["", "windows", "% shown", "FA / 1000 clean", "RMSE vs clean (shown)"], tab
    ):
        out(ln)
    out("")
    out(
        f"budget (dFA <= +{FA_BUDGET}, d shown >= -{SHOWN_BUDGET} pp): "
        f"{'MET' if ok else 'EXCEEDED'}"
    )
    out("")
    out("### Benefit: late pairs injected (lateness U(0.08, 0.16))")
    tab = []
    for scn, seed0 in (("held", 1900000), ("regular", 1950000)):
        for rate in (1, 2, 3):
            for lab, pk in (("off", OFF), ("on", ON)):
                rs = run(scn, rate, pk, n, seed0)
                tab.append(line(f"{scn} {rate}% {lab}", summarize(rs)) + [silent(rs)])
    for ln in fmt_table(HDR + ["silent failures"], tab):
        out(ln)
    out("")
    out("ADOPTED: PAIR_LS_ON=True" if ok else "NOT ADOPTED")
    out.save()
    return ok


if __name__ == "__main__":
    main(int(sys.argv[1]) if len(sys.argv) > 1 else 400)
