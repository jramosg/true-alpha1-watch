import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Test;

// Hand-written tests (the vector tests are generated, see
// scripts/gen_test_data.py). Run them with scripts/run_tests.sh.

// Float arithmetic as the SPEC assumes it: binary32, no fused multiply-add,
// Math.ln returns a Float.
(:test)
function t_float_semantics(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var e12 = 1.0f / 4096.0f;
    var a = 1.0f + e12;
    var c = 1.0f + 1.0f / 2048.0f;
    // a * a = 1 + 2^-11 + 2^-24: rounds to 1 + 2^-11 (a tie, to even). Fused,
    // the difference would be 2^-24 (0x33800000).
    t.flt("a*a - c is not fused", a * a - c, "00000000");
    t.flt("2^24 + 1 rounds to 2^24", 16777216.0f + 1.0f, "4b800000");
    t.flt("1/3", 1.0f / 3.0f, "3eaaaaab");
    t.flt("0.1 + 0.2", 0.1f + 0.2f, "3e99999a");
    t.flt("ticks 407 -> ms", Harness.rrOf(407), "43c6bb00");
    t.flt("(float)123456789", 123456789.toFloat(), "4ceb79a3");
    t.num("toNumber truncates", (2.99f).toNumber(), 2);
    t.num("Math.ln(Float) is a Float",
          (Math.ln(1.5f) instanceof Float) ? 1 : 0, 1);
    return t.report("float_semantics", logger);
}

// Math.ln against the correctly rounded float32 logarithm that dfa_f32.py
// uses, on a grid that spans the F^2 values of the DFA.
(:test)
function t_ln_matches_port(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var n = Vectors.LN_X.length() / 8;
    var exact = 0;
    var diffs = "";
    for (var i = 0; i < n; i += 1) {
        var xs = Vectors.LN_X.substring(8 * i, 8 * i + 8) as String;
        var x = Harness.hexToFloat(xs);
        var want = Vectors.LN_Y.substring(8 * i, 8 * i + 8) as String;
        var got = Harness.hex32(Math.ln(x).toFloat());
        t.checks += 1;
        if (got.equals(want)) {
            exact += 1;
        } else {
            diffs += " x=" + xs + " got=" + got + " want=" + want;
            // a different last bit is expected to be rare and tiny
            var d = (Harness.hexToFloat(got) - Harness.hexToFloat(want))
                .abs();
            if (d > 1.0e-6f) {
                t.bad("ln(" + xs + "): got " + got + ", want " + want);
            }
        }
    }
    Harness.emit(logger, "A1TEST|ln_table|points=" + n + "|bitExact=" + exact
                 + "|different=" + (n - exact) + diffs);
    return t.report("ln_matches_port", logger);
}

// A gap: pending raw beats are dropped (flag DROPPED, in order, before the
// GAP marker), the window is empty and nothing is shown.
(:test)
function t_gap_semantics(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var e = new Alpha1Engine();
    for (var i = 0; i < 12; i += 1) {
        e.addBeat(500.0f);
    }
    t.num("pending after 12 beats", e.pendingCount(), 5);
    t.num("corrected after 12 beats", e.correctedCount(), 7);
    e.markGap(-1);
    var want = [0, 0, 0, 0, 0, 0, 0, 5, 5, 5, 5, 5, 6] as Array<Number>;
    t.num("queue size", e.clsSize(), want.size());
    for (var i = 0; i < want.size() && e.clsSize() > 0; i += 1) {
        t.num("queue[" + i + "]", e.clsFlag(), want[i]);
        t.flt("queue rr[" + i + "]", e.clsRr(),
              (want[i] == 6) ? "00000000" : "43fa0000");
        e.clsPop();
    }
    t.num("pending after gap", e.pendingCount(), 0);
    t.num("valid after gap", e.isValid() ? 1 : 0, 0);
    t.num("reason after gap", e.getReason(), Alpha1Reason.WARMUP);
    t.num("window after gap", e.getWindowBeats(), 0);
    t.num("after gap flag", e.isAfterGap() ? 1 : 0, 1);
    e.addBeat(500.0f);
    t.num("pending after the first beat", e.pendingCount(), 1);
    e.reset();
    t.num("reset: beats", e.getTotalBeats(), 0);
    t.num("reset: corrected", e.correctedCount(), 0);
    t.num("reset: after gap", e.isAfterGap() ? 1 : 0, 0);
    return t.report("gap_semantics", logger);
}

// A gap during an evaluation throws its result away: nothing is shown, no
// evaluation is counted, and a stray step does nothing.
(:test)
function t_gap_aborts_evaluation(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var v = Vectors.load(2);
    var ticks = v["ticks"] as Array<Number>;
    var e = new Alpha1Engine();
    for (var i = 0; i < ticks.size(); i += 1) {
        e.addBeat(Harness.rrOf(ticks[i]));
    }
    e.startEvaluation();
    t.num("gate passed: evaluating", e.isEvaluating() ? 1 : 0, 1);
    e.stepEvaluation();
    e.stepEvaluation();
    var evals = e.getEvalCount();
    t.num("still evaluating", e.isEvaluating() ? 1 : 0, 1);
    e.markGap(-1);
    t.num("aborted", e.isEvaluating() ? 1 : 0, 0);
    t.num("valid after abort", e.isValid() ? 1 : 0, 0);
    t.num("reason after abort", e.getReason(), Alpha1Reason.WARMUP);
    e.stepEvaluation();
    t.num("a stray step completes nothing", e.getEvalCount(), evals);
    e.startEvaluation();
    t.num("evaluation after the gap: gated out", e.isEvaluating() ? 1 : 0, 0);
    t.num("reason", e.getReason(), Alpha1Reason.WARMUP);
    t.num("window", e.getWindowBeats(), 0);
    return t.report("gap_aborts_evaluation", logger);
}

// Hot path allocation: after one warm-up pass, feeding all the beats of a
// vector again and running evaluations leaves the used heap exactly where
// it was.
(:test)
function t_no_allocation_in_hot_path(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var v = Vectors.load(7);   // 08_ectopic_pairs: every correction path
    var ticks = v["ticks"] as Array<Number>;
    var e = new Alpha1Engine();
    var rr = new [ticks.size()] as Array<Float>;
    for (var i = 0; i < ticks.size(); i += 1) {
        rr[i] = Harness.rrOf(ticks[i]);
    }
    var used0 = 0;
    var used1 = 0;
    var ticksRun = 0;
    for (var pass = 0; pass < 2; pass += 1) {
        if (pass == 1) {
            used0 = System.getSystemStats().usedMemory;
        }
        for (var i = 0; i < rr.size(); i += 1) {
            e.addBeat(rr[i]);
            while (e.clsSize() > 0) {
                e.clsPop();
            }
            if (i % 5 == 4) {
                e.tick();
                ticksRun += 1;
            }
        }
        for (var k = 0; k < 10; k += 1) {
            e.startEvaluation();
            while (e.isEvaluating()) {
                e.stepEvaluation();
            }
        }
    }
    used1 = System.getSystemStats().usedMemory;
    Harness.emit(logger, "A1MEM|hot_path|used before=" + used0 + "|after="
                 + used1 + "|beats=" + (2 * rr.size()) + "|ticks=" + ticksRun
                 + "|evals=" + e.getEvalCount());
    t.num("used heap unchanged by the second pass", used1 - used0, 0);
    t.checks += 1;
    if (e.getEvalCount() < 20) {
        t.bad("too few evaluations ran: " + e.getEvalCount());
    }
    return t.report("no_allocation_in_hot_path", logger);
}

// Heap taken by the engine's fixed buffers (all of them are allocated in
// the constructor).
(:test)
function t_engine_memory(logger as Test.Logger) as Boolean {
    var before = System.getSystemStats().usedMemory;
    var e = new Alpha1Engine();
    var after = System.getSystemStats().usedMemory;
    Harness.emit(logger, "A1MEM|engine|bytes=" + (after - before)
                 + "|total=" + System.getSystemStats().totalMemory
                 + "|beats=" + e.getTotalBeats());
    var t = new Tally();
    t.checks += 1;
    if (after - before > 16384) {
        t.bad("the engine takes " + (after - before) + " bytes");
    }
    return t.report("engine_memory", logger);
}

// Time per phase at the largest window (vector 13: HR 238, the window holds
// the most beats) on the simulator. The simulator is NOT a watch: these
// numbers only compare the phases with each other.
(:test)
function t_phase_timing_worst_case(logger as Test.Logger) as Boolean {
    var v = Vectors.load(12);
    var ticks = v["ticks"] as Array<Number>;
    var e = new Alpha1Engine();
    var rr = new [ticks.size()] as Array<Float>;
    for (var i = 0; i < ticks.size(); i += 1) {
        rr[i] = Harness.rrOf(ticks[i]);
    }
    var t0 = System.getTimer();
    var beatMax = 0;
    for (var i = 0; i < rr.size(); i += 1) {
        var b0 = System.getTimer();
        e.addBeat(rr[i]);
        var bm = System.getTimer() - b0;
        if (bm > beatMax) {
            beatMax = bm;
        }
        while (e.clsSize() > 0) {
            e.clsPop();
        }
    }
    var beatsMs = System.getTimer() - t0;
    var reps = 30;
    var sum = new [Limits.ENGINE_PERIOD] as Array<Number>;
    var mx = new [Limits.ENGINE_PERIOD] as Array<Number>;
    for (var ph = 0; ph < Limits.ENGINE_PERIOD; ph += 1) {
        sum[ph] = 0;
        mx[ph] = 0;
    }
    for (var r = 0; r < reps; r += 1) {
        for (var ph = 0; ph < Limits.ENGINE_PERIOD; ph += 1) {
            var p0 = System.getTimer();
            if (ph == 0) {
                e.startEvaluation();
            } else {
                e.stepEvaluation();
            }
            var ms = System.getTimer() - p0;
            sum[ph] += ms;
            if (ms > mx[ph]) {
                mx[ph] = ms;
            }
        }
    }
    var line = "A1TIME|window=" + e.getWindowBeats() + "|valid="
        + e.isValid() + "|beats=" + rr.size() + " in " + beatsMs
        + " ms (worst addBeat " + beatMax + " ms)|reps=" + reps;
    for (var ph = 0; ph < Limits.ENGINE_PERIOD; ph += 1) {
        line += "|P" + ph + " mean=" + (sum[ph].toFloat() / reps).format("%.1f")
            + " max=" + mx[ph];
    }
    Harness.emit(logger, line);
    return true;
}

// Garbage in, no exception out, and the buffers stay inside their bounds:
// random RR (also far outside the physiological range), random gaps,
// evaluations through tick().
(:test)
function t_fuzz_robustness(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var e = new Alpha1Engine();
    var seed = 12345;
    var evals = 0;
    for (var i = 0; i < 6000; i += 1) {
        seed = (seed * 75 + 74) % 65537;
        var r = 400.0f + (seed % 101).toFloat();
        if (seed % 17 == 0) {
            r = (seed % 5000 + 1).toFloat();
        } else if (seed % 211 == 0) {
            r = 0.5f;
        } else if (seed % 313 == 0) {
            r = 100000.0f;
        }
        if (seed % 701 == 0) {
            e.markGap(-1);
        }
        e.addBeat(r);
        if (i % 3 == 0) {
            e.tick();
        }
        if (e.clsSize() > Limits.ENGINE_OUT || e.pendingCount() > 5
                || e.getWindowBeats() > Limits.ENGINE_CAP) {
            t.bad("a buffer left its bounds at beat " + i);
        }
        if (e.clsSize() > 12) {
            while (e.clsSize() > 0) {
                e.clsPop();
            }
        }
        if (e.isValid()) {
            evals += 1;
        }
    }
    Harness.emit(logger, "A1TEST|fuzz|shown " + evals + " times|evals="
                 + e.getEvalCount() + "|queueLost=" + e.clsLost());
    t.checks += 1;
    return t.report("fuzz_robustness", logger);
}

// Mildly dirty data (0.4 % absurd values, a 400-500 ms texture) passes the
// gate now and then: the DFA runs on it and must give a finite number.
(:test)
function t_fuzz_light_dirty_data(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var e = new Alpha1Engine();
    var seed = 777;
    var shown = 0;
    var lo = 100.0f;
    var hi = -100.0f;
    for (var i = 0; i < 4000; i += 1) {
        seed = (seed * 75 + 74) % 65537;
        var r = 400.0f + (seed % 101).toFloat();
        if (seed % 251 == 0) {
            r = (seed % 3000 + 1).toFloat();
        }
        e.addBeat(r);
        if (i % 3 == 0) {
            e.tick();
        }
        while (e.clsSize() > 0) {
            e.clsPop();
        }
        if (e.isValid()) {
            shown += 1;
            var a = e.getAlpha1();
            t.checks += 1;
            if (!(a == a) || a < -1.0f || a > 3.0f) {
                t.bad("alpha1 out of range or NaN at beat " + i + ": " + a);
            }
            lo = (a < lo) ? a : lo;
            hi = (a > hi) ? a : hi;
        }
    }
    Harness.emit(logger, "A1TEST|fuzz_light|valid on " + shown
                 + " of 1334 ticks|alpha1 " + lo.format("%.3f") + ".."
                 + hi.format("%.3f") + "|evals=" + e.getEvalCount());
    t.checks += 1;
    if (shown == 0) {
        t.bad("the gate never passed: the DFA did not run");
    }
    return t.report("fuzz_light_dirty_data", logger);
}

// The strangest series possible: a constant RR (nothing to measure) passes
// the gate and must end as "degenerate", never as a number.
(:test)
function t_degenerate_constant_rr(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var e = new Alpha1Engine();
    for (var i = 0; i < 400; i += 1) {
        e.addBeat(500.0f);
    }
    e.startEvaluation();
    while (e.isEvaluating()) {
        e.stepEvaluation();
    }
    t.num("constant RR: reason", e.getReason(), Alpha1Reason.DEGENERATE);
    t.num("constant RR: not shown", e.isValid() ? 1 : 0, 0);
    t.num("constant RR: window", e.getWindowBeats(), 240);
    t.num("constant RR: transitional", e.isTransitional() ? 1 : 0, 0);
    return t.report("degenerate_constant_rr", logger);
}

// Hand-made series for SPEC 4.4.1 and 4.4.2 (the vectors cover both on
// simulated data). Feeds 30 beats of `base` (the reference is full and its
// MAD is 0, so every tolerance is its floor), the beat a, the beat b (none
// when b is 0) and 12 beats of `base`. out[0] and out[1] get the verdicts of
// raw beats 30 and 31 (a, then b or the next beat).
function feedAround(e as Alpha1Engine, base as Float, a as Float, b as Float,
                    out as Array<Number>) as Void {
    var seen = 0;
    var n = (b > 0.0f) ? 44 : 43;
    for (var i = 0; i < n; i += 1) {
        var r = base;
        if (i == 30) {
            r = a;
        } else if (i == 31 && b > 0.0f) {
            r = b;
        }
        e.addBeat(r);
        while (e.clsSize() > 0) {
            if (seen == 30 || seen == 31) {
                out[seen - 30] = e.clsFlag();
            }
            seen += 1;
            e.clsPop();
        }
    }
}

// SPEC 4.4.1: in an 800 ms series (normal band 680..920, dip band below 736
// and above 864) the pair 700, 900 is inside the normal band but keeps the
// period (mean 800): one ectopic pair. Expected values: dfa_f32.py.
(:test)
function t_pair_rule_mild_ectopic(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var f = [-1, -1] as Array<Number>;
    var e = new Alpha1Engine();
    t.num("PAIR_ENABLED", Alpha1Engine.PAIR_ENABLED ? 1 : 0, 1);
    t.num("PAIR_LS_ENABLED", Alpha1Engine.PAIR_LS_ENABLED ? 1 : 0, 1);

    feedAround(e, 800.0f, 700.0f, 900.0f, f);
    t.num("700,900: first", f[0], BeatFlag.ECTOPIC);
    t.num("700,900: second", f[1], BeatFlag.ECTOPIC);
    var at = e.correctedCount() - 1 - 30;
    t.flt("700,900: corrected first", e.correctedBack(at),
          Harness.hex32(800.0f));
    t.flt("700,900: corrected second", e.correctedBack(at - 1),
          Harness.hex32(800.0f));
    t.num("700,900: corrected flag", e.correctedFlagBack(at),
          BeatFlag.ECTOPIC);

    // Not deep enough (760 is above the dip band): two normal beats.
    e.reset();
    feedAround(e, 800.0f, 760.0f, 840.0f, f);
    t.num("760,840: first", f[0], BeatFlag.OK);
    t.num("760,840: second", f[1], BeatFlag.OK);

    // No rise after the dip: a normal beat, then a normal one.
    e.reset();
    feedAround(e, 800.0f, 700.0f, 800.0f, f);
    t.num("700,800: first", f[0], BeatFlag.OK);
    t.num("700,800: second", f[1], BeatFlag.OK);

    // A dip then a rise that do not keep the period (mean 850 is outside
    // the 4 % match band): the normal path decides, 700 is normal and 1000
    // is an outlier.
    e.reset();
    feedAround(e, 800.0f, 700.0f, 1000.0f, f);
    t.num("700,1000: first", f[0], BeatFlag.OK);
    t.num("700,1000: second", f[1], BeatFlag.OUTLIER);

    // Rise before dip (a late beat and its compensation, R-peak jitter) is
    // the mirrored rule: the same ectopic pair, mean 800.
    e.reset();
    feedAround(e, 800.0f, 900.0f, 700.0f, f);
    t.num("900,700: first", f[0], BeatFlag.ECTOPIC);
    t.num("900,700: second", f[1], BeatFlag.ECTOPIC);
    at = e.correctedCount() - 1 - 30;
    t.flt("900,700: corrected first", e.correctedBack(at),
          Harness.hex32(800.0f));

    // Mirrored pair not deep enough (840 is below the dip band edge 864).
    e.reset();
    feedAround(e, 800.0f, 840.0f, 760.0f, f);
    t.num("840,760: first", f[0], BeatFlag.OK);
    t.num("840,760: second", f[1], BeatFlag.OK);

    // Mirrored pair that does not keep the period (mean 850, outside the
    // 4 % match band): the pair rule is silent; the sums rule takes the
    // beats four at a time (3300 / 4 = 825; three give 833.3, above the
    // 832 band edge), as it does with the rule off (dfa_f32.py).
    e.reset();
    feedAround(e, 800.0f, 1000.0f, 700.0f, f);
    t.num("1000,700: first", f[0], BeatFlag.ECTOPIC);
    t.num("1000,700: second", f[1], BeatFlag.ECTOPIC);
    at = e.correctedCount() - 1 - 30;
    t.flt("1000,700: corrected first", e.correctedBack(at),
          Harness.hex32(825.0f));

    // Rise and dip in the bands but mean 750, below the match band: the
    // pair rule must stay silent. 900 is a normal beat and 600 an outlier;
    // without the match check both would become an ectopic pair of 750.
    e.reset();
    feedAround(e, 800.0f, 900.0f, 600.0f, f);
    t.num("900,600: first", f[0], BeatFlag.OK);
    t.num("900,600: second", f[1], BeatFlag.OUTLIER);
    return t.report("pair_rule_mild_ectopic", logger);
}

// SPEC 4.4.2: the product has the low-HR opening of the TAU_MIN floor off;
// the test-only switch turns it on. 900 ms series, floor 0.25: a 700 ms beat
// is normal when open (lower limit 675) and an outlier otherwise (765). In a
// 700 ms series the floor is 0.15 + 0.10 / 3 (lower limit 571.7): 580 is
// normal when open, a 5-beat ectopic reconstruction otherwise.
(:test)
function t_lowhr_opening_switch(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var f = [-1, -1] as Array<Number>;
    var e = new Alpha1Engine();
    t.num("LOWHR_ENABLED", Alpha1Engine.LOWHR_ENABLED ? 1 : 0, 0);

    feedAround(e, 900.0f, 700.0f, 0.0f, f);
    t.num("default 900/700", f[0], BeatFlag.OUTLIER);
    e.reset();
    feedAround(e, 700.0f, 580.0f, 0.0f, f);
    t.num("default 700/580", f[0], BeatFlag.ECTOPIC);

    e.reset();
    e.setLowHrForTest(true);
    feedAround(e, 900.0f, 700.0f, 0.0f, f);
    t.num("open 900/700", f[0], BeatFlag.OK);
    e.reset();
    feedAround(e, 700.0f, 580.0f, 0.0f, f);
    t.num("open 700/580", f[0], BeatFlag.OK);
    // Above 600 ms only: at 500 ms the floor stays TAU_MIN (lower limit 425).
    e.reset();
    feedAround(e, 500.0f, 400.0f, 0.0f, f);
    t.num("open 500/400 (no opening)", f[0], BeatFlag.ECTOPIC);

    // Back to the default: reset() does not change the switch.
    e.reset();
    e.setLowHrForTest(false);
    feedAround(e, 900.0f, 700.0f, 0.0f, f);
    t.num("closed again 900/700", f[0], BeatFlag.OUTLIER);
    return t.report("lowhr_opening_switch", logger);
}

// Raw beats: 30 of 800 ms, then `reps` times the beat a (followed by b unless
// b is 0), then the probe beat, then 12 of 800 ms. Returns the verdict of the
// probe.
function feedProbe(e as Alpha1Engine, a as Float, b as Float, reps as Number,
                   probe as Float) as Number {
    var per = (b > 0.0f) ? 2 : 1;
    var at = 30 + reps * per;
    var seen = 0;
    var verdict = -1;
    for (var i = 0; i < at + 13; i += 1) {
        var r = 800.0f;
        if (i >= 30 && i < at) {
            r = (per == 2 && (i - 30) % 2 == 1) ? b : a;
        } else if (i == at) {
            r = probe;
        }
        e.addBeat(r);
        while (e.clsSize() > 0) {
            if (seen == at) {
                verdict = e.clsFlag();
            }
            seen += 1;
            e.clsPop();
        }
    }
    return verdict;
}

// SPEC 4.5: of the reconstructed beats only the ECTOPIC ones (same number of
// beats) go back into the reference, and the reseed after RESEED_N non-OK
// verdicts in a row still happens. In an 800 ms series the pair 730, 930 is an
// ECTOPIC pair of mean 830 (inside the 4 % match band, so it enters the
// reference); a lone 1660 is a MISSED beat split in two of 830 (it does not).
// The probe beat of 700 ms is normal while the reference holds 800s (lower
// limit 680) but not once it holds 830s (lower limit 705.5). Expected values:
// dfa_f32.py.
(:test)
function t_ectopic_reenters_reference(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var e = new Alpha1Engine();
    t.num("no reconstruction: probe", feedProbe(e, 800.0f, 0.0f, 0, 700.0f),
          BeatFlag.OK);
    e.reset();
    t.num("4 ectopic pairs: probe", feedProbe(e, 730.0f, 930.0f, 4, 700.0f),
          BeatFlag.OUTLIER);
    e.reset();
    t.num("5 ectopic pairs: probe", feedProbe(e, 730.0f, 930.0f, 5, 700.0f),
          BeatFlag.OUTLIER);
    // The 6th non-OK verdict in a row empties the reference (the pushes of
    // that pair come first): the probe goes through the seeding rule.
    e.reset();
    t.num("6 ectopic pairs: probe", feedProbe(e, 730.0f, 930.0f, 6, 700.0f),
          BeatFlag.OK);
    e.reset();
    t.num("5 missed beats: probe", feedProbe(e, 1660.0f, 0.0f, 5, 700.0f),
          BeatFlag.OK);
    e.reset();
    t.num("6 missed beats: probe", feedProbe(e, 1660.0f, 0.0f, 6, 700.0f),
          BeatFlag.OK);
    return t.report("ectopic_reenters_reference", logger);
}

// Feeds count beats of ticks from index `from`, emptying the verdict queue.
function feedTicks(e as Alpha1Engine, ticks as Array<Number>, from as Number,
                   count as Number) as Void {
    for (var i = from; i < from + count; i += 1) {
        e.addBeat(Harness.rrOf(ticks[i]));
        while (e.clsSize() > 0) {
            e.clsPop();
        }
    }
}

function runEvaluation(e as Alpha1Engine) as Void {
    e.startEvaluation();
    while (e.isEvaluating()) {
        e.stepEvaluation();
    }
}

// SPEC 4.6.1: a hole of up to G_SOFT_MS keeps the window, the shown value and
// the evaluation; the value gets the transitional mark; the beats on both sides
// are one window with a junction, and the DFA leaves out the boxes that
// straddle it. Series: vector 03 (clean, 160 bpm, a window of 319 beats),
// a 4 s hole, then its first 60 beats again. Expected values: dfa_f32.py
// (the junction is at index 264; with no gap, alpha1 of the first window is
// 3f48172c).
(:test)
function t_soft_gap_keeps_window(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var ticks = Vectors.load(2)["ticks"] as Array<Number>;
    var e = new Alpha1Engine();
    t.num("SOFT_GAP_ENABLED", Alpha1Engine.SOFT_GAP_ENABLED ? 1 : 0, 1);
    feedTicks(e, ticks, 0, ticks.size());
    runEvaluation(e);
    t.num("before: shown", e.isValid() ? 1 : 0, 1);
    t.num("before: transitional", e.isTransitional() ? 1 : 0, 0);
    t.num("before: window", e.getWindowBeats(), 319);
    t.flt("before: alpha1", e.getAlpha1(), "3f48172c");

    e.markGap(4000);
    t.num("hole: still shown", e.isValid() ? 1 : 0, 1);
    t.num("hole: transitional", e.isTransitional() ? 1 : 0, 1);
    t.num("hole: not an after-gap window", e.isAfterGap() ? 1 : 0, 0);
    t.num("hole: window kept", e.getWindowBeats(), 319);
    t.num("hole: pending beats dropped", e.pendingCount(), 0);
    t.num("hole: corrected beats kept", e.correctedCount(), ticks.size() - 5);
    var want = [5, 5, 5, 5, 5, 6] as Array<Number>;
    t.num("hole: verdict queue", e.clsSize(), want.size());
    for (var i = 0; i < want.size() && e.clsSize() > 0; i += 1) {
        t.num("hole: queue[" + i + "]", e.clsFlag(), want[i]);
        e.clsPop();
    }

    feedTicks(e, ticks, 0, 60);
    // The first corrected beat after the hole is the oldest of the 55 the
    // engine has classified so far; its JUNC bit is masked off.
    t.num("junction mark: verdict", e.correctedFlagBack(54), BeatFlag.OK);
    runEvaluation(e);
    t.num("after: reason", e.getReason(), Alpha1Reason.OK);
    t.num("after: shown", e.isValid() ? 1 : 0, 1);
    t.num("after: transitional (a hole in the window)",
          e.isTransitional() ? 1 : 0, 1);
    t.num("after: window", e.getWindowBeats(), 319);
    t.flt("after: artifact %", e.getArtifactPct(), "00000000");
    t.flt("after: alpha1 without the boxes of the junction", e.getAlpha1(),
          "3f2e178c");
    return t.report("soft_gap_keeps_window", logger);
}

// SPEC 4.6: more than G_SOFT_MS, an unknown length and an empty window are the
// hard reset (nothing shown, the window starts again, an after-gap window);
// exactly G_SOFT_MS is still a short hole.
(:test)
function t_hard_gap_beyond_soft_limit(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var ticks = Vectors.load(2)["ticks"] as Array<Number>;
    var e = new Alpha1Engine();
    var ms = [6000, 6001, -1] as Array<Number>;
    for (var k = 0; k < ms.size(); k += 1) {
        e.reset();
        feedTicks(e, ticks, 0, ticks.size());
        runEvaluation(e);
        e.markGap(ms[k]);
        var soft = (ms[k] >= 0 && ms[k] <= Alpha1Engine.G_SOFT_MS);
        var label = "gap " + ms[k];
        t.num(label + ": shown", e.isValid() ? 1 : 0, soft ? 1 : 0);
        t.num(label + ": after gap", e.isAfterGap() ? 1 : 0, soft ? 0 : 1);
        t.num(label + ": window", e.getWindowBeats(), soft ? 319 : 0);
        t.num(label + ": reason", e.getReason(),
              soft ? Alpha1Reason.OK : Alpha1Reason.WARMUP);
        t.num(label + ": marker queued", e.clsSize(), 6);
    }
    // Nothing to keep: a hole before the first corrected beat is hard.
    e.reset();
    e.markGap(1000);
    t.num("empty window: after gap", e.isAfterGap() ? 1 : 0, 1);
    return t.report("hard_gap_beyond_soft_limit", logger);
}

// An evaluation in progress goes on through a short hole (its snapshot is its
// own) and gives the value of the window it started with (3f48172c, no gap);
// it arrives after the hole, so it is marked. A hard gap aborts it
// (t_gap_aborts_evaluation).
(:test)
function t_soft_gap_keeps_evaluation(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var ticks = Vectors.load(2)["ticks"] as Array<Number>;
    var e = new Alpha1Engine();
    feedTicks(e, ticks, 0, ticks.size());
    e.startEvaluation();
    e.stepEvaluation();
    e.stepEvaluation();
    var evals = e.getEvalCount();
    e.markGap(5000);
    t.num("evaluation goes on", e.isEvaluating() ? 1 : 0, 1);
    feedTicks(e, ticks, 0, 8);
    while (e.isEvaluating()) {
        e.stepEvaluation();
    }
    t.num("evaluation completed", e.getEvalCount() - evals, 1);
    t.num("shown", e.isValid() ? 1 : 0, 1);
    t.flt("alpha1 of its own window", e.getAlpha1(), "3f48172c");
    t.num("window", e.getWindowBeats(), 319);
    t.num("marked: it arrives after the hole", e.isTransitional() ? 1 : 0, 1);
    return t.report("soft_gap_keeps_evaluation", logger);
}

// BeatFeed (the queue -> engine path of Alpha1Field): vector 03 (a 319-beat
// window, evaluated) is queued beat by beat with made-up times, then a hole of
// each kind comes. Counts the GAP markers the engine queued (the FIT verdict
// queue) and pops everything.
function popGaps(e as Alpha1Engine) as Number {
    var gaps = 0;
    while (e.clsSize() > 0) {
        if (e.clsFlag() == BeatFlag.GAP) {
            gaps += 1;
        }
        e.clsPop();
    }
    return gaps;
}

// Queues count beats of ticks from index `from` (each one RR after the
// previous one, the first one at t0 + the RR) and drains after each. Returns
// the time of the last one.
function queueBeats(q as RrQueue, f as BeatFeed, e as Alpha1Engine,
                    ticks as Array<Number>, from as Number, count as Number,
                    t0 as Number) as Number {
    var t = t0;
    for (var i = from; i < from + count; i += 1) {
        var rr = Harness.rrOf(ticks[i]);
        t += rr.toNumber();
        q.push(rr, t);
        f.drain(Limits.RR_SLOTS);
        popGaps(e);
    }
    return t;
}

(:test)
function t_beat_feed_holes(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var ticks = Vectors.load(2)["ticks"] as Array<Number>;
    var q = new RrQueue();
    var e = new Alpha1Engine();
    var f = new BeatFeed(q, e);

    // 1. Nothing is marked, 4.5 s go by: a short hole (SPEC 4.6.1).
    var t0 = queueBeats(q, f, e, ticks, 0, ticks.size(), 0);
    runEvaluation(e);
    t.num("primed: shown", e.isValid() ? 1 : 0, 1);
    t.num("primed: transitional", e.isTransitional() ? 1 : 0, 0);
    q.push(Harness.rrOf(ticks[0]), t0 + 4500);
    f.drain(Limits.RR_SLOTS);
    t.num("4.5 s: one GAP marker", popGaps(e), 1);
    t.num("4.5 s: window kept", e.isAfterGap() ? 1 : 0, 0);
    t.num("4.5 s: shown", e.isValid() ? 1 : 0, 1);
    t.num("4.5 s: transitional", e.isTransitional() ? 1 : 0, 1);

    // 2. A marker of the receiver and a beat 2 s later (less than GAP_MS):
    // still a hole, and a short one.
    e.reset();
    f.reset();
    t0 = queueBeats(q, f, e, ticks, 0, ticks.size(), 0);
    runEvaluation(e);
    q.pushGap(t0 + 100, true);
    q.push(Harness.rrOf(ticks[0]), t0 + 2000);
    f.drain(Limits.RR_SLOTS);
    t.num("marker, 2 s: one GAP marker", popGaps(e), 1);
    t.num("marker, 2 s: window kept", e.isAfterGap() ? 1 : 0, 0);
    t.num("marker, 2 s: transitional", e.isTransitional() ? 1 : 0, 1);

    // 3. A marker of a hole that cannot be measured (a reconnection): the
    // window starts again at once, and the beat that follows is no new gap.
    e.reset();
    f.reset();
    t0 = queueBeats(q, f, e, ticks, 0, ticks.size(), 0);
    runEvaluation(e);
    q.pushGap(t0 + 100, false);
    f.drain(Limits.RR_SLOTS);
    t.num("unknown: one GAP marker", popGaps(e), 1);
    t.num("unknown: window restarted", e.isAfterGap() ? 1 : 0, 1);
    t.num("unknown: not shown", e.isValid() ? 1 : 0, 0);
    q.push(Harness.rrOf(ticks[0]), t0 + 2000);
    f.drain(Limits.RR_SLOTS);
    t.num("unknown, then a beat: no second marker", popGaps(e), 0);

    // 4. 7 s without beats and no marker: longer than G_SOFT_MS, hard.
    e.reset();
    f.reset();
    t0 = queueBeats(q, f, e, ticks, 0, ticks.size(), 0);
    runEvaluation(e);
    q.push(Harness.rrOf(ticks[0]), t0 + 7000);
    f.drain(Limits.RR_SLOTS);
    t.num("7 s: one GAP marker", popGaps(e), 1);
    t.num("7 s: window restarted", e.isAfterGap() ? 1 : 0, 1);

    // 5. The field's timer: 3.5 s of silence leaves the engine alone (the
    // value is only hidden on the screen); G_SOFT_MS later it starts again,
    // once, and the beat that comes back is no new gap.
    e.reset();
    f.reset();
    t0 = queueBeats(q, f, e, ticks, 0, ticks.size(), 0);
    runEvaluation(e);
    f.onSilence(3500);
    t.num("silence 3.5 s: no gap", popGaps(e), 0);
    t.num("silence 3.5 s: shown", e.isValid() ? 1 : 0, 1);
    f.onSilence(6001);
    f.onSilence(7001);
    t.num("silence 6 s: one GAP marker", popGaps(e), 1);
    t.num("silence 6 s: window restarted", e.isAfterGap() ? 1 : 0, 1);
    q.push(Harness.rrOf(ticks[0]), t0 + 9000);
    f.drain(Limits.RR_SLOTS);
    t.num("silence, then a beat: no second marker", popGaps(e), 0);

    // 6. The queue overflowed: beats were lost, the length is unknown.
    e.reset();
    f.reset();
    t0 = queueBeats(q, f, e, ticks, 0, ticks.size(), 0);
    runEvaluation(e);
    var tt = t0;
    for (var i = 0; i < Limits.RR_QUEUE + 10; i += 1) {
        tt += 375;
        q.push(Harness.rrOf(ticks[i]), tt);
    }
    var gaps = 0;
    while (q.size() > 0) {
        f.drain(Limits.RR_SLOTS);
        gaps += popGaps(e);
    }
    t.num("overflow: one GAP marker", gaps, 1);
    t.num("overflow: window restarted", e.isAfterGap() ? 1 : 0, 1);

    // 7. Nothing before the first beat: markers and silence are ignored.
    e.reset();
    f.reset();
    q.clear();
    q.pushGap(0, true);
    q.pushGap(1, false);
    f.onSilence(1000000);
    f.drain(Limits.RR_SLOTS);
    queueBeats(q, f, e, ticks, 0, 30, 5000);
    t.num("before the first beat: no marker", popGaps(e), 0);
    t.num("before the first beat: no restart", e.isAfterGap() ? 1 : 0, 0);
    return t.report("beat_feed_holes", logger);
}

// Reconstructed beats (MISSED / EXTRA / ECTOPIC) must not enter _ref or reset
// _outRun, so rapid HR transitions or initial settling noise cannot lock the
// reference onto a harmonic (2x or 1/2x RR).
(:test)
function t_no_harmonic_lock(logger as Test.Logger) as Boolean {
    var t = new Tally();

    // (a) fast drop 180 -> 95 bpm
    var e = new Alpha1Engine();
    for (var i = 0; i < 30; i += 1) {
        e.addBeat(333.0f);
    }
    for (var i = 0; i < 12; i += 1) {
        e.addBeat(333.0f + (632.0f - 333.0f) * i.toFloat() / 11.0f);
    }
    for (var i = 0; i < 250; i += 1) {
        e.addBeat(632.0f + 15.0f * Math.sin(i.toFloat() * 0.6f).toFloat());
        while (e.clsSize() > 0) {
            e.clsPop();
        }
    }
    e.startEvaluation();
    while (e.isEvaluating()) {
        e.stepEvaluation();
    }
    t.num("drop 180->95: valid", e.isValid() ? 1 : 0, 1);
    t.num("drop 180->95: reason", e.getReason(), Alpha1Reason.OK);
    t.flt("drop 180->95: art 0%", e.getArtifactPct(), "00000000");

    // (b) fast jump 53 -> 110 bpm
    e.reset();
    for (var i = 0; i < 30; i += 1) {
        e.addBeat(1132.0f);
    }
    for (var i = 0; i < 8; i += 1) {
        e.addBeat(1132.0f + (545.0f - 1132.0f) * i.toFloat() / 7.0f);
    }
    for (var i = 0; i < 250; i += 1) {
        e.addBeat(545.0f + 10.0f * Math.sin(i.toFloat() * 0.6f).toFloat());
        while (e.clsSize() > 0) {
            e.clsPop();
        }
    }
    e.startEvaluation();
    while (e.isEvaluating()) {
        e.stepEvaluation();
    }
    t.num("jump 53->110: valid", e.isValid() ? 1 : 0, 1);
    t.num("jump 53->110: reason", e.getReason(), Alpha1Reason.OK);
    t.flt("jump 53->110: art 0%", e.getArtifactPct(), "00000000");

    // (c) 5 short settling beats -> clean 53 bpm
    e.reset();
    for (var i = 0; i < 5; i += 1) {
        e.addBeat(560.0f);
    }
    for (var i = 0; i < 200; i += 1) {
        e.addBeat(1132.0f + 30.0f * Math.sin(i.toFloat() * 0.9f).toFloat());
        while (e.clsSize() > 0) {
            e.clsPop();
        }
    }
    e.startEvaluation();
    while (e.isEvaluating()) {
        e.stepEvaluation();
    }
    t.num("5 short->53bpm: valid", e.isValid() ? 1 : 0, 1);
    t.num("5 short->53bpm: reason", e.getReason(), Alpha1Reason.OK);
    t.flt("5 short->53bpm: art 0%", e.getArtifactPct(), "00000000");

    return t.report("no_harmonic_lock", logger);
}

function mkAntPkt(page as Number, mid as Number, bt as Number,
                  cnt as Number, hr as Number) as Array<Number> {
    return [page & 0xFF, 0,
            mid & 0xFF, (mid >> 8) & 0xFF,
            bt & 0xFF, (bt >> 8) & 0xFF,
            cnt & 0xFF, hr & 0xFF] as Array<Number>;
}

// Short ANT+ RF drops (2..KMAX beats within Limits.GAP_MS) must be forwarded
// as fused intervals (or Page 4 split + fused remainder) rather than resetting
// the 120 s window as a GAP.
(:test)
function t_ant_short_drop_recovery(logger as Test.Logger) as Boolean {
    var t = new Tally();

    // 1. Normal beatDelta == 1
    var q1 = new RrQueue();
    var m1 = new SensorManager(q1, new SettingsData());
    m1.startWithoutRadios();
    var a1 = new AntHrmReceiver(m1);
    a1.processBroadcast(mkAntPkt(0, 0, 0, 0, 154), 1000);
    t.num("seed: empty queue", q1.size(), 0);
    a1.processBroadcast(mkAntPkt(0, 0, 400, 1, 154), 1390);
    t.num("delta=1: size", q1.size(), 1);
    t.flt("delta=1: rr", q1.peekRr(), Harness.hex32(Harness.rrOf(400)));
    q1.pop();

    // 2. beatDelta == 2, page == 4 across 16-bit rollover
    var q2 = new RrQueue();
    var m2 = new SensorManager(q2, new SettingsData());
    m2.startWithoutRadios();
    var a2 = new AntHrmReceiver(m2);
    a2.processBroadcast(mkAntPkt(0, 0, 65400, 10, 154), 1000);
    a2.processBroadcast(mkAntPkt(4, 200, 600, 12, 154), 1720);
    t.num("delta=2 p4 rollover: size", q2.size(), 2);
    t.flt("delta=2 p4 rollover: rr1", q2.peekRr(),
          Harness.hex32(Harness.rrOf(336)));
    q2.pop();
    t.flt("delta=2 p4 rollover: rr2", q2.peekRr(),
          Harness.hex32(Harness.rrOf(400)));
    q2.pop();

    // 3. beatDelta == 2, page == 0 -> fused interval, no gap
    a2.processBroadcast(mkAntPkt(0, 0, 1400, 14, 154), 2500);
    t.num("delta=2 p0: size", q2.size(), 1);
    t.flt("delta=2 p0: rr", q2.peekRr(), Harness.hex32(Harness.rrOf(800)));
    q2.pop();

    // 4. beatDelta == 3, page == 4 -> fused remainder + clean last beat
    a2.processBroadcast(mkAntPkt(4, 2200, 2600, 17, 154), 3670);
    t.num("delta=3 p4: size", q2.size(), 2);
    t.flt("delta=3 p4: rr1", q2.peekRr(), Harness.hex32(Harness.rrOf(800)));
    q2.pop();
    t.flt("delta=3 p4: rr2", q2.peekRr(), Harness.hex32(Harness.rrOf(400)));
    q2.pop();

    // 5. beatDelta == 4, page == 7 -> fused interval, no gap
    a2.processBroadcast(mkAntPkt(7, 0, 4200, 21, 154), 5230);
    t.num("delta=4 p7: size", q2.size(), 1);
    t.flt("delta=4 p7: rr", q2.peekRr(), Harness.hex32(Harness.rrOf(1600)));
    q2.pop();

    // 6. beatDelta == 2, page == 4 with bogus midBeatTime -> falls back to fused
    a2.processBroadcast(mkAntPkt(4, 0, 5000, 23, 154), 6010);
    t.num("delta=2 p4 bogus mid: size", q2.size(), 1);
    t.flt("delta=2 p4 bogus mid: rr", q2.peekRr(),
          Harness.hex32(Harness.rrOf(800)));
    q2.pop();

    // 7. beatDelta == 6 (> KMAX) -> gap marker
    a2.processBroadcast(mkAntPkt(0, 0, 7400, 29, 154), 8350);
    t.num("delta=6: size", q2.size(), 1);
    t.flt("delta=6: gap marker", q2.peekRr(), "00000000");
    q2.pop();

    // 8. beatDelta == 2 with rxElapsed >= GAP_MS -> gap marker
    a2.processBroadcast(mkAntPkt(0, 0, 8200, 31, 154), 11850);
    t.num("stale rxElapsed: size", q2.size(), 1);
    t.flt("stale rxElapsed: gap marker", q2.peekRr(), "00000000");
    q2.pop();

    // 9. End-to-end 120 s+ tempo stream (~390 ms RR) with 2-, 3-, 4-beat drops
    var q3 = new RrQueue();
    var m3 = new SensorManager(q3, new SettingsData());
    m3.startWithoutRadios();
    var a3 = new AntHrmReceiver(m3);
    var e = new Alpha1Engine();

    var bt = 0;
    var cnt = 0;
    var nowMs = 1000;
    var sawGap = false;
    a3.processBroadcast(mkAntPkt(0, 0, bt, cnt, 154), nowMs);

    var i = 1;
    while (i <= 340) {
        if (i == 100) {
            // 2-beat drop on page 0
            var dt = 800;
            bt = (bt + dt) & 0xFFFF;
            cnt = (cnt + 2) & 0xFF;
            nowMs += (dt * 1000) / 1024;
            a3.processBroadcast(mkAntPkt(0, 0, bt, cnt, 154), nowMs);
            i += 2;
        } else if (i == 180) {
            // 3-beat drop on page 4
            var mid = (bt + 800) & 0xFFFF;
            var dt = 1200;
            bt = (bt + dt) & 0xFFFF;
            cnt = (cnt + 3) & 0xFF;
            nowMs += (dt * 1000) / 1024;
            a3.processBroadcast(mkAntPkt(4, mid, bt, cnt, 154), nowMs);
            i += 3;
        } else if (i == 260) {
            // 4-beat drop on page 7
            var dt = 1600;
            bt = (bt + dt) & 0xFFFF;
            cnt = (cnt + 4) & 0xFF;
            nowMs += (dt * 1000) / 1024;
            a3.processBroadcast(mkAntPkt(7, 0, bt, cnt, 154), nowMs);
            i += 4;
        } else {
            var dt = 400 + ((i % 7) - 3) * 4;
            bt = (bt + dt) & 0xFFFF;
            cnt = (cnt + 1) & 0xFF;
            nowMs += (dt * 1000) / 1024;
            a3.processBroadcast(mkAntPkt(0, 0, bt, cnt, 154), nowMs);
            i += 1;
        }
        while (q3.size() > 0) {
            var rr = q3.peekRr();
            q3.pop();
            if (rr <= 0.0f) {
                sawGap = true;
            } else {
                e.addBeat(rr);
            }
            while (e.clsSize() > 0) {
                e.clsPop();
            }
        }
    }

    e.startEvaluation();
    while (e.isEvaluating()) {
        e.stepEvaluation();
    }
    t.num("e2e: no gap markers", sawGap ? 1 : 0, 0);
    t.num("e2e: not after gap", e.isAfterGap() ? 1 : 0, 0);
    t.num("e2e: valid", e.isValid() ? 1 : 0, 1);
    t.num("e2e: reason OK", e.getReason(), Alpha1Reason.OK);
    t.checks += 1;
    var art = e.getArtifactPct();
    if (!(art > 0.0f && art < 3.0f)) {
        t.bad("e2e: unexpected artifactPct " + art);
    }

    return t.report("ant_short_drop_recovery", logger);
}

// What writeFit() does with the stage at the end of a second.
function endSecond(fit as FitFields) as Void {
    fit.writeRecord(Limits.FIT_NONE, Limits.FIT_NONE, 0);
}

// Verdicts of the engine that become final while the activity timer is not
// running cannot be recorded (no FIT RECORD is written then): VerdictFeed
// drains and discards them, and the first recorded second afterwards starts
// with a GAP marker, before any beat. FitFields(null, ...) has no fields and
// only the staging arrays, which is all this needs.
(:test)
function t_fit_pause_gap_marker(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var e = new Alpha1Engine();
    var fit = new FitFields(null, true, false);
    var f = new VerdictFeed();
    for (var i = 0; i < 12; i += 1) {
        e.addBeat(500.0f);
    }
    t.num("12 beats: final verdicts", e.clsSize(), 7);

    // Timer running: up to RR_SLOTS beats staged, the rest waits.
    f.feed(true, e, fit);
    t.num("running: staged", fit.stagedCount(), Limits.RR_SLOTS);
    t.num("running: first rr", fit.stagedRr(0), 500);
    t.num("running: first flag", fit.stagedFlag(0), BeatFlag.OK);
    t.num("running: left in the engine", e.clsSize(), 1);
    t.num("running: no marker due", f.markerDue() ? 1 : 0, 0);
    endSecond(fit);
    t.num("stage cleared by the record", fit.stagedCount(), 0);

    // Timer paused: 9 verdicts become final, none is staged, all are drained.
    for (var i = 0; i < 8; i += 1) {
        e.addBeat(500.0f);
    }
    t.num("paused: verdicts waiting", e.clsSize(), 9);
    f.feed(false, e, fit);
    t.num("paused: nothing staged", fit.stagedCount(), 0);
    t.num("paused: queue drained", e.clsSize(), 0);
    t.num("paused: marker due", f.markerDue() ? 1 : 0, 1);
    endSecond(fit);

    // Still paused: nothing changes, the marker stays due (once).
    e.addBeat(500.0f);
    f.feed(false, e, fit);
    t.num("paused again: nothing staged", fit.stagedCount(), 0);
    t.num("paused again: queue drained", e.clsSize(), 0);

    // Timer running again: the marker is the first slot, then the beats.
    for (var i = 0; i < 3; i += 1) {
        e.addBeat(500.0f);
    }
    t.num("resumed: verdicts waiting", e.clsSize(), 3);
    f.feed(true, e, fit);
    t.num("resumed: staged", fit.stagedCount(), 4);
    t.num("resumed: marker rr", fit.stagedRr(0), 0);
    t.num("resumed: marker flag", fit.stagedFlag(0), BeatFlag.GAP);
    t.num("resumed: beat 1 rr", fit.stagedRr(1), 500);
    t.num("resumed: beat 1 flag", fit.stagedFlag(1), BeatFlag.OK);
    t.num("resumed: beat 3 flag", fit.stagedFlag(3), BeatFlag.OK);
    t.num("resumed: marker consumed", f.markerDue() ? 1 : 0, 0);
    endSecond(fit);

    // Next second: no second marker.
    e.addBeat(500.0f);
    f.feed(true, e, fit);
    t.num("next second: staged", fit.stagedCount(), 1);
    t.num("next second: flag", fit.stagedFlag(0), BeatFlag.OK);
    endSecond(fit);
    return t.report("fit_pause_gap_marker", logger);
}

(:test)
function t_fit_gap_marker_never_lost(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var e = new Alpha1Engine();
    var fit = new FitFields(null, true, false);
    var f = new VerdictFeed();
    for (var i = 0; i < 20; i += 1) {
        e.addBeat(500.0f);
    }
    var waiting = e.clsSize();
    f.markBreak();

    // A full stage (cannot happen at the start of a second, but the marker
    // must not depend on it): nothing is staged, so no beat overtakes it.
    for (var i = 0; i < Limits.RR_SLOTS; i += 1) {
        fit.stage(500.0f, BeatFlag.OK);
    }
    f.feed(true, e, fit);
    t.num("full stage: unchanged", fit.stagedCount(), Limits.RR_SLOTS);
    t.num("full stage: marker still due", f.markerDue() ? 1 : 0, 1);
    t.num("full stage: engine queue kept", e.clsSize(), waiting);

    // Room again: the marker goes first and the beats fill the rest.
    endSecond(fit);
    f.feed(true, e, fit);
    t.num("room: staged", fit.stagedCount(), Limits.RR_SLOTS);
    t.num("room: marker rr", fit.stagedRr(0), 0);
    t.num("room: marker flag", fit.stagedFlag(0), BeatFlag.GAP);
    t.num("room: marker is the only one", countFlag(fit, BeatFlag.GAP), 1);
    t.num("room: beats behind it", e.clsSize(),
          waiting - (Limits.RR_SLOTS - 1));
    t.num("room: marker consumed", f.markerDue() ? 1 : 0, 0);
    endSecond(fit);

    // A pause shorter than a verdict: nothing was discarded, the callback
    // alone asks for the marker, and it goes alone.
    var e2 = new Alpha1Engine();
    var f2 = new VerdictFeed();
    f2.markBreak();
    f2.feed(true, e2, fit);
    t.num("break only: staged", fit.stagedCount(), 1);
    t.num("break only: flag", fit.stagedFlag(0), BeatFlag.GAP);
    endSecond(fit);

    // New activity: reset forgets a pending marker.
    f2.markBreak();
    f2.reset();
    f2.feed(true, e2, fit);
    t.num("after reset: nothing staged", fit.stagedCount(), 0);
    return t.report("fit_gap_marker_never_lost", logger);
}

function countFlag(fit as FitFields, flag as Number) as Number {
    var n = 0;
    for (var i = 0; i < fit.stagedCount(); i += 1) {
        n += (fit.stagedFlag(i) == flag) ? 1 : 0;
    }
    return n;
}

// The engine's own queue holds ENGINE_OUT verdicts. While the timer is off it
// is drained every second so it cannot overflow silently; if it did overflow
// (clsLost grows), that loss is marked too, running or not.
(:test)
function t_fit_queue_overflow_marked(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var e = new Alpha1Engine();
    var fit = new FitFields(null, true, false);
    var f = new VerdictFeed();

    // Overflow while paused: drained, one marker afterwards (not two).
    for (var i = 0; i < 60; i += 1) {
        e.addBeat(500.0f);
    }
    t.num("paused overflow: queue full", e.clsSize(), Limits.ENGINE_OUT);
    t.checks += 1;
    if (e.clsLost() == 0) {
        t.bad("paused overflow: the test did not overflow the queue");
    }
    f.feed(false, e, fit);
    t.num("paused overflow: drained", e.clsSize(), 0);
    f.feed(true, e, fit);
    t.num("paused overflow: marker first", fit.stagedFlag(0), BeatFlag.GAP);
    t.num("paused overflow: only the marker", fit.stagedCount(), 1);
    endSecond(fit);
    f.feed(true, e, fit);
    t.num("paused overflow: no second marker", fit.stagedCount(), 0);

    // Overflow while running (lost grows): marker before the survivors.
    var lost0 = e.clsLost();
    for (var i = 0; i < 60; i += 1) {
        e.addBeat(500.0f);
    }
    t.checks += 1;
    if (e.clsLost() <= lost0) {
        t.bad("running overflow: the test did not overflow the queue");
    }
    f.feed(true, e, fit);
    t.num("running overflow: staged", fit.stagedCount(), Limits.RR_SLOTS);
    t.num("running overflow: marker first", fit.stagedFlag(0), BeatFlag.GAP);
    t.num("running overflow: marker rr", fit.stagedRr(0), 0);
    t.num("running overflow: beat after it", fit.stagedFlag(1), BeatFlag.OK);
    t.num("running overflow: one marker", countFlag(fit, BeatFlag.GAP), 1);
    endSecond(fit);

    // Engine gap markers and DROPPED beats are discarded like any verdict.
    var e3 = new Alpha1Engine();
    var f3 = new VerdictFeed();
    for (var i = 0; i < 12; i += 1) {
        e3.addBeat(500.0f);
    }
    e3.markGap(-1);
    f3.feed(false, e3, fit);
    t.num("gap while paused: drained", e3.clsSize(), 0);
    t.num("gap while paused: nothing staged", fit.stagedCount(), 0);
    f3.feed(true, e3, fit);
    t.num("gap while paused: one marker", fit.stagedCount(), 1);
    t.num("gap while paused: GAP", fit.stagedFlag(0), BeatFlag.GAP);
    endSecond(fit);

    // The engine reset (new activity) zeroes clsLost; with the feed reset
    // the next loss is still noticed.
    e.reset();
    f.reset();
    for (var i = 0; i < 60; i += 1) {
        e.addBeat(500.0f);
    }
    f.feed(true, e, fit);
    t.num("after reset: overflow marked", fit.stagedFlag(0), BeatFlag.GAP);
    endSecond(fit);
    return t.report("fit_queue_overflow_marked", logger);
}

// The feed allocates nothing once warm: net heap use is unchanged by a long
// run of pause / resume cycles.
(:test)
function t_fit_feed_no_allocation(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var e = new Alpha1Engine();
    var fit = new FitFields(null, true, false);
    var f = new VerdictFeed();
    var used0 = 0;
    var used1 = 0;
    for (var pass = 0; pass < 2; pass += 1) {
        if (pass == 1) {
            used0 = System.getSystemStats().usedMemory;
        }
        for (var s = 0; s < 200; s += 1) {
            for (var k = 0; k < 4; k += 1) {
                e.addBeat(500.0f);
            }
            f.feed((s % 40) < 25, e, fit);
            endSecond(fit);
        }
    }
    used1 = System.getSystemStats().usedMemory;
    Harness.emit(logger, "A1MEM|fit_feed|used before=" + used0 + "|after="
                 + used1);
    t.num("used heap unchanged by the second pass", used1 - used0, 0);
    return t.report("fit_feed_no_allocation", logger);
}

// The two values written for "no alpha1 this second": the FIT invalid value
// of FLOAT32 (Compatible, the default setting) or -1.0 (Audit). The simulator
// wrote exactly FF FF FF FF to the FIT for it (docs/FIT_FIELDS.md); a value
// is only turned into it when it is Limits.FIT_NONE, every other one passes.
(:test)
function t_fit_invalid_value(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var audit = new FitFields(null, true, false);
    var compat = new FitFields(null, true, true);
    t.num("default setting is Compatible",
          new SettingsData().fitInvalid ? 1 : 0, 1);
    t.flt("audit: none stays -1.0", audit.fitValue(Limits.FIT_NONE),
          "bf800000");
    t.flt("audit: 0.75", audit.fitValue(0.75f), "3f400000");
    t.flt("compat: none is the FIT invalid value",
          compat.fitValue(Limits.FIT_NONE), "ffffffff");
    t.flt("compat: 0.75 unchanged", compat.fitValue(0.75f), "3f400000");
    t.flt("compat: 0.0 unchanged", compat.fitValue(0.0f), "00000000");
    t.flt("compat: 100.0 unchanged", compat.fitValue(100.0f), "42c80000");
    // The records and the laps go through the same conversion, never throw.
    for (var s = 0; s < 3; s += 1) {
        compat.writeRecord(Limits.FIT_NONE, Limits.FIT_NONE, 0);
        compat.writeLap(Limits.FIT_NONE, 0.5f);
    }
    t.num("compat: nothing staged by the records", compat.stagedCount(), 0);
    return t.report("fit_invalid_value", logger);
}

// rr_ticks (FIT field 11) is the strap's own unit, 1/1024 s, recovered from
// the float32 interval the receivers produce, (ticks * 1000.0f) / 1024.0f:
// the stage writes ticksOf(rr) = (rr * 1.024f + 0.5f).toNumber(). Every
// ticks value the receivers can forward must come back exactly, and the
// float rebuilt from it must be the same float bit for bit (so a replay of
// the file reproduces the watch's alpha1). 1..3072 covers every interval
// below GAP_MS (3000 ms = 3072 ticks), so the 2000 ms RR limit (2048 ticks)
// and the fused ANT+ sums too; the same formula was checked over 1..65535 in
// numpy float32.
// Bounded loops, nothing allocated: the second pass leaves the heap alone.
(:test)
function t_fit_rr_ticks_roundtrip(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var fit = new FitFields(null, true, false);
    var bad = 0;
    var firstBad = 0;
    var used0 = 0;
    var used1 = 0;
    for (var pass = 0; pass < 2; pass += 1) {
        if (pass == 1) {
            used0 = System.getSystemStats().usedMemory;
        }
        for (var k = 1; k <= 3072; k += 1) {
            var rr = Harness.rrOf(k);
            var back = fit.ticksOf(rr);
            if (back != k || Harness.rrOf(back) != rr) {
                bad += 1;
                if (firstBad == 0) {
                    firstBad = k;
                }
            }
        }
    }
    used1 = System.getSystemStats().usedMemory;
    Harness.emit(logger, "A1MEM|fit_rr_ticks|used before=" + used0
                 + "|after=" + used1 + "|bad=" + bad);
    t.num("ticks 1..3072 that do not round-trip", bad, 0);
    t.num("first one", firstBad, 0);
    t.num("used heap unchanged by the second pass", used1 - used0, 0);
    // The ends and the values the receivers name.
    t.num("1 tick", fit.ticksOf(Harness.rrOf(1)), 1);
    t.num("2000 ms = 2048 ticks", fit.ticksOf(2000.0f), 2048);
    t.num("2048 ticks", fit.ticksOf(Harness.rrOf(2048)), 2048);
    t.flt("2048 ticks is exactly 2000 ms", Harness.rrOf(2048), "44fa0000");
    t.num("a GAP marker carries 0", fit.ticksOf(0.0f), 0);
    t.num("fits UINT16", (fit.ticksOf(Harness.rrOf(3072)) <= 65535) ? 1 : 0,
          1);
    return t.report("fit_rr_ticks_roundtrip", logger);
}

// What reaches the FIT arrays: rr_ticks is staged next to rr_flag, in the
// same slot order, 0 in a GAP marker slot and in every empty slot, and
// cleared by the record like the others. (The staged ms, stagedRr(), are only
// kept for these tests: rr_ticks replaced rr_ms in the FIT.)
(:test)
function t_fit_rr_ticks_stage(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var e = new Alpha1Engine();
    var fit = new FitFields(null, true, false);
    var f = new VerdictFeed();
    var ticks = [830, 826, 835, 829, 841, 833, 828, 838, 831, 827, 836, 832];
    for (var i = 0; i < ticks.size(); i += 1) {
        e.addBeat(Harness.rrOf(ticks[i]));
    }
    t.num("12 beats: final verdicts", e.clsSize(), 7);
    f.feed(true, e, fit);
    t.num("staged", fit.stagedCount(), Limits.RR_SLOTS);
    for (var i = 0; i < Limits.RR_SLOTS; i += 1) {
        t.num("slot " + i + " ticks", fit.stagedTicks(i), ticks[i]);
        t.num("slot " + i + " staged ms are the rounded ms", fit.stagedRr(i),
              (Harness.rrOf(ticks[i]) + 0.5f).toNumber());
        t.num("slot " + i + " flag", fit.stagedFlag(i), BeatFlag.OK);
    }
    endSecond(fit);
    for (var i = 0; i < Limits.RR_SLOTS; i += 1) {
        t.num("cleared by the record, slot " + i, fit.stagedTicks(i), 0);
    }

    // A marker first (rr_ticks 0, flag GAP), then the beat that was waiting;
    // the other slots stay 0.
    f.markBreak();
    f.feed(true, e, fit);
    t.num("marker + 1 beat staged", fit.stagedCount(), 2);
    t.num("marker rr_ticks", fit.stagedTicks(0), 0);
    t.num("marker staged ms", fit.stagedRr(0), 0);
    t.num("marker flag", fit.stagedFlag(0), BeatFlag.GAP);
    t.num("beat after the marker", fit.stagedTicks(1), ticks[6]);
    for (var i = 2; i < Limits.RR_SLOTS; i += 1) {
        t.num("empty slot " + i, fit.stagedTicks(i), 0);
    }
    endSecond(fit);

    // A fused interval of the ANT+ short-drop path (a sum of whole ticks,
    // computed as the receivers do) and a gap marker.
    fit.stage(Harness.rrOf(1666), BeatFlag.MISSED);
    fit.stage(0.0f, BeatFlag.GAP);
    t.num("fused interval", fit.stagedTicks(0), 1666);
    t.num("gap", fit.stagedTicks(1), 0);
    return t.report("fit_rr_ticks_stage", logger);
}

// BikeMetrics: the power averages, the lap power and the rolling alpha1.
(:test)
function t_bike_power(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var b = new BikeMetrics();
    t.near("no sample yet", b.power(3), -1.0f, 0.001f);
    t.num("no meter", b.hasPower() ? 1 : 0, 0);
    b.pushPower(100);
    b.pushPower(200);
    t.near("fewer samples than n", b.power(3), 150.0f, 0.001f);
    b.pushPower(300);
    t.near("3 s", b.power(3), 200.0f, 0.001f);
    t.near("1 s is the latest", b.power(1), 300.0f, 0.001f);
    b.pushPower(0);
    t.near("coasting counts: (200+300+0)/3", b.power(3), 500.0f / 3.0f,
           0.001f);
    // A dropout (null) is skipped but still uses up one of the n seconds.
    b.pushPower(null);
    t.near("dropout inside 3 s: (300+0)/2", b.power(3), 150.0f, 0.001f);
    t.num("dropout now", b.hasPower() ? 1 : 0, 0);
    t.near("n = 0 behaves as 1", b.power(0), -1.0f, 0.001f);
    // The ring holds POWER_BUF seconds: 40 pushes, the 30 s mean is the last
    // 30 values.
    var c = new BikeMetrics();
    for (var i = 1; i <= 40; i += 1) {
        c.pushPower(i);
    }
    // The last 30 pushes are 11..40: mean 25.5.
    t.near("30 s ring", c.power(30), 25.5f, 0.001f);
    t.near("n above the ring is capped", c.power(99), 25.5f, 0.001f);
    t.near("3 s of the ring", c.power(3), 39.0f, 0.001f);
    return t.report("bike_power", logger);
}

(:test)
function t_bike_lap_power(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var b = new BikeMetrics();
    t.near("before the first sample", b.lapPower(), -1.0f, 0.001f);
    b.lapAddPower(200);
    b.lapAddPower(0);
    b.lapAddPower(null);
    b.lapAddPower(400);
    t.near("zeros count, nulls do not", b.lapPower(), 200.0f, 0.001f);
    t.num("seconds", b.lapPowerSeconds(), 3);
    b.lapReset();
    t.near("lap reset", b.lapPower(), -1.0f, 0.001f);
    b.lapAddPower(250);
    b.reset();
    t.near("activity reset", b.lapPower(), -1.0f, 0.001f);
    return t.report("bike_lap_power", logger);
}

(:test)
function t_bike_alpha_window(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var b = new BikeMetrics();
    t.near("empty", b.alphaAvg(100, 180), -1.0f, 0.001f);
    b.pushAlpha(10, 1.00f);
    b.pushAlpha(20, 0.90f);
    t.near("two evaluations are not a mean", b.alphaAvg(30, 180), -1.0f,
           0.001f);
    b.pushAlpha(30, 0.80f);
    t.near("three", b.alphaAvg(30, 180), 0.90f, 0.0001f);
    // Window edge: an evaluation exactly windowSec old is out.
    t.near("10 s evaluation leaves a 170 s window at t = 180",
           b.alphaAvg(180, 170), -1.0f, 0.001f);
    b.pushAlpha(190, 0.70f);
    b.pushAlpha(200, 0.60f);
    b.pushAlpha(210, 0.50f);
    t.near("only the last 3 within 30 s... 25 s window at t = 210",
           b.alphaAvg(210, 25), 0.60f, 0.0001f);
    t.near("120 s window at t = 210", b.alphaAvg(210, 120), 0.60f, 0.0001f);
    // Overflow: more than ALPHA_WIN_CAP keeps the newest.
    var c = new BikeMetrics();
    for (var i = 0; i < Limits.ALPHA_WIN_CAP + 10; i += 1) {
        c.pushAlpha(i * 10, (i < 10) ? 5.0f : 1.0f);
    }
    var now = (Limits.ALPHA_WIN_CAP + 9) * 10;
    t.near("old evaluations overwritten", c.alphaAvg(now, 10000), 1.0f,
           0.0001f);
    c.reset();
    t.near("reset", c.alphaAvg(now, 10000), -1.0f, 0.001f);
    return t.report("bike_alpha_window", logger);
}

(:test)
function t_bike_ever_had_power(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var b = new BikeMetrics();
    t.num("initial everHadPower", b.everHadPower() ? 1 : 0, 0);
    b.pushPower(null);
    t.num("after null everHadPower", b.everHadPower() ? 1 : 0, 0);
    b.pushPower(0);
    t.num("after 0W everHadPower", b.everHadPower() ? 1 : 0, 1);
    b.pushPower(null);
    t.num("stays true after dropout", b.everHadPower() ? 1 : 0, 1);
    b.reset();
    t.num("resets to false", b.everHadPower() ? 1 : 0, 0);
    b.pushPower(185);
    t.num("after 185W everHadPower", b.everHadPower() ? 1 : 0, 1);
    return t.report("bike_ever_had_power", logger);
}

(:test)
function t_engine_warmup_remaining(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var e = new Alpha1Engine();
    t.num("initial warmup", e.getWarmupRemainingSec(), 120);
    for (var i = 0; i < 60; i += 1) {
        e.addBeat(500.0f);
    }
    var rem = e.getWarmupRemainingSec();
    t.checks += 1;
    if (rem <= 60 || rem >= 120) {
        t.bad("expected 60 < rem < 120 after 60x500ms, got " + rem);
    }
    for (var i = 0; i < 240; i += 1) {
        e.addBeat(500.0f);
    }
    t.num("full window warmup", e.getWarmupRemainingSec(), 0);
    e.markGap(-1);
    t.num("after hard gap warmup", e.getWarmupRemainingSec(), 120);
    return t.report("engine_warmup_remaining", logger);
}

(:test)
function t_warmup_readiness_parity(logger as Test.Logger) as Boolean {
    var t = new Tally();
    // Exact parity with Python readiness.submax_z_to_score()
    t.near("z=0.0", WarmupReadiness.zToScore(0.0f), 78.0f, 0.01f);
    t.near("z=+1.0", WarmupReadiness.zToScore(1.0f), 90.12f, 0.05f);
    t.near("z=-1.0", WarmupReadiness.zToScore(-1.0f), 50.14f, 0.05f);
    t.near("z=-2.0", WarmupReadiness.zToScore(-2.0f), 36.95f, 0.05f);

    var r = new WarmupReadiness();
    var cfg = new SettingsData();
    cfg.readinessMode = ReadinessMode.LAB;
    cfg.warmupBaseA1 = 1.00f;
    cfg.warmupBaseHr = 135;
    cfg.warmupBaseSd = 0.05f;
    cfg.hrVt1Cap = 155;
    r.configure(cfg);
    r.setLastBaseTsForTest(0, 1000000);

    // Rejected before 180 s, transitional, high artifacts, or HR above cap
    t.num("too early", r.onEval(120, 120, 1.00f, 0.5f, false, 135) ? 1 : 0, 0);
    t.num("transitional", r.onEval(200, 200, 1.00f, 0.5f, true, 135) ? 1 : 0, 0);
    t.num("artifacts", r.onEval(210, 210, 1.00f, 3.5f, false, 135) ? 1 : 0, 0);
    t.num("hr above cap", r.onEval(220, 220, 1.00f, 0.5f, false, 165) ? 1 : 0, 0);
    t.num("not locked yet", r.isLocked() ? 1 : 0, 0);

    // 5 clean evals still unlocked; 6th locks with exact baseline score 78.0
    for (var i = 0; i < 5; i += 1) {
        t.num("eval " + i, r.onEval(240 + i * 10, 240 + i * 10, 1.00f, 0.5f, false, 135) ? 1 : 0, 0);
    }
    t.num("6th eval locks", r.onEval(300, 300, 1.00f, 0.5f, false, 135) ? 1 : 0, 1);
    t.num("locked", r.isLocked() ? 1 : 0, 1);
    t.near("warmup_a1", r.getWarmupA1(), 1.00f, 0.001f);
    t.near("baseline score", r.getScore(), 78.0f, 0.05f);
    t.num("shown within hold", r.shouldShow(450) ? 1 : 0, 1);
    t.num("hidden after hold", r.shouldShow(490) ? 1 : 0, 0);
    t.num("tier ready", r.tierCode(), 2);
    t.num("colorCode ready=7", r.colorCode(), 7);
    t.num("badge ready", r.formatBadge("RDY", "CAL", "LAB CFG").equals("RDY 78") ? 1 : 0, 1);

    // L1: profile change after lock must be ignored
    r.setBikeProfile(true);
    t.num("profile frozen after lock", r.isBikeProfile() ? 1 : 0, 0);

    // H3: custom Lab SD (0.05) -> -0.05 residual gives z = -1.0 -> score ~50.14
    var rSd = new WarmupReadiness();
    rSd.configure(cfg);
    rSd.setLastBaseTsForTest(0, 1000000);
    for (var s = 0; s < 6; s += 1) {
        rSd.onEval(240 + s * 10, 240 + s * 10, 0.95f, 0.5f, false, 135);
    }
    t.near("lab sd z=-1.0 score", rSd.getScore(), 50.14f, 0.1f);
    t.num("colorCode caution=8", rSd.colorCode(), 8);

    // PRIME (>= 85) -> colorCode 6; RECOVER (< 45) -> colorCode 5
    var rPrime = new WarmupReadiness();
    rPrime.configure(cfg);
    rPrime.setLastBaseTsForTest(0, 1000000);
    for (var sp = 0; sp < 6; sp += 1) {
        rPrime.onEval(240 + sp * 10, 240 + sp * 10, 1.05f, 0.5f, false, 135);
    }
    t.num("tier prime", rPrime.tierCode(), 1);
    t.num("colorCode prime=6", rPrime.colorCode(), 6);

    var rRec = new WarmupReadiness();
    rRec.configure(cfg);
    rRec.setLastBaseTsForTest(0, 1000000);
    for (var sr = 0; sr < 6; sr += 1) {
        rRec.onEval(240 + sr * 10, 240 + sr * 10, 0.85f, 0.5f, false, 135);
    }
    t.num("tier recover", rRec.tierCode(), 4);
    t.num("colorCode recover=5", rRec.colorCode(), 5);

    // Calibrating badge includes 1/3 progress and grey colorCode 3
    var rCal = new WarmupReadiness();
    rCal.setSkipStorageForTest(true);
    var cfgCal = new SettingsData();
    cfgCal.readinessMode = ReadinessMode.AUTO;
    cfgCal.hrVt1Cap = 155;
    rCal.configure(cfgCal);
    rCal.setLastBaseTsForTest(0, 1000000);
    for (var sc = 0; sc < 6; sc += 1) {
        rCal.onEval(240 + sc * 10, 240 + sc * 10, 0.98f, 0.5f, false, 135);
    }
    t.num("cal colorCode=3", rCal.colorCode(), 3);
    t.num("cal progress 1/3", rCal.calProgressText().equals("1/3") ? 1 : 0, 1);
    t.num("cal badge 1/3", rCal.formatBadge("RDY", "CAL", "LAB CFG").equals("RDY CAL 1/3") ? 1 : 0, 1);

    // Split-session protection (warm-up + separate 3x10' within 6 hours)
    var r2 = new WarmupReadiness();
    r2.configure(cfg);
    r2.setLastBaseTsForTest(1000000, 1001800); // 30 min later -> suppressed
    t.num("split suppressed", r2.isSuppressed() ? 1 : 0, 1);
    for (var j = 0; j < 8; j += 1) {
        t.num("suppressed eval " + j,
              r2.onEval(240 + j * 10, 240 + j * 10, 0.70f, 0.5f, false, 135) ? 1 : 0, 0);
    }
    t.num("stays unlocked while suppressed", r2.isLocked() ? 1 : 0, 0);

    // Next day (24 h later) -> active again
    r2.setLastBaseTsForTest(1000000, 1086400);
    t.num("next day active", r2.isSuppressed() ? 1 : 0, 0);

    // L2: slow steep running climb (< 15m/eval) & descent (> 6%) are both skipped
    var r3 = new WarmupReadiness();
    r3.configure(cfg);
    r3.setLastBaseTsForTest(0, 1000000);
    for (var k = 0; k < 12; k += 1) {
        var d = (k * 8).toFloat();
        var alt = (k * 0.8f); // +10% slow climb (8m/eval -> cumulative 16m >= 15m)
        r3.onEvalWithTerrain(240 + k * 10, 240 + k * 10, 0.80f, 0.5f, false, 135, alt, d, false);
    }
    // At most 1st seed eval + 1 intermediate eval accepted, never reaches 6
    t.num("slow steep run climb skipped", r3.isLocked() ? 1 : 0, 0);

    // Acute hypoxic altitude (>= 1600 m and >= +600 m above home) vs acclimatized
    var r4 = new WarmupReadiness();
    r4.configure(cfg);
    r4.setLastBaseTsForTest(0, 1000000);
    r4.setBaseAltForTest(100.0f);
    r4.setAltCampForTest(0);
    for (var m = 0; m < 6; m += 1) {
        r4.onEvalWithTerrain(240 + m * 10, 240 + m * 10, 0.90f, 0.5f, false, 135, 2150.0f, ((m + 1) * 40).toFloat(), true);
    }
    t.num("acute hypoxia detected", r4.isHypoxic() ? 1 : 0, 1);

    // M3: after 12 altitude camp sessions, hypoxia clears AND stays clear on
    // consecutive altitude sessions (does not reset _altCamp back to 0).
    var rCamp = new WarmupReadiness();
    rCamp.setSkipStorageForTest(true);
    var cfgAuto = new SettingsData();
    cfgAuto.readinessMode = ReadinessMode.AUTO;
    cfgAuto.hrVt1Cap = 155;
    rCamp.configure(cfgAuto);
    rCamp.setLastBaseTsForTest(0, 1000000);
    rCamp.setBaseAltForTest(100.0f);
    rCamp.setAltCampForTest(12);
    for (var mc = 0; mc < 6; mc += 1) {
        rCamp.onEvalWithTerrain(240 + mc * 10, 240 + mc * 10, 0.94f, 0.5f, false, 135, 2150.0f, ((mc + 1) * 40).toFloat(), true);
    }
    t.num("12-day camp acclimatized", rCamp.isHypoxic() ? 1 : 0, 0);
    rCamp.commitBaseline();
    t.num("camp counter preserved at altitude", rCamp.getAltCampForTest(), 12);
    t.num("camp session learned baseline", rCamp.getBaseCount(), 1);
    t.near("camp baseA1 learned", rCamp.getBaseA1ForTest(), 0.94f, 0.001f);

    // Consecutive 13th altitude session after reset stays non-hypoxic
    rCamp.reset();
    rCamp.setLastBaseTsForTest(0, 1086400);
    for (var mc2 = 0; mc2 < 6; mc2 += 1) {
        rCamp.onEvalWithTerrain(240 + mc2 * 10, 240 + mc2 * 10, 0.96f, 0.5f, false, 135, 2150.0f, ((mc2 + 1) * 40).toFloat(), true);
    }
    t.num("13th altitude session still acclimatized", rCamp.isHypoxic() ? 1 : 0, 0);
    rCamp.commitBaseline();
    t.num("13th session increments baseCount", rCamp.getBaseCount(), 2);
    t.near("EWMA baseA1 after 2nd session", rCamp.getBaseA1ForTest(), 0.95f, 0.002f);

    // Return to sea level resets camp counter
    rCamp.reset();
    rCamp.setLastBaseTsForTest(0, 1172800);
    for (var ms = 0; ms < 6; ms += 1) {
        rCamp.onEvalWithTerrain(240 + ms * 10, 240 + ms * 10, 1.00f, 0.5f, false, 135, 100.0f, ((ms + 1) * 40).toFloat(), true);
    }
    rCamp.commitBaseline();
    t.num("sea level resets camp counter", rCamp.getAltCampForTest(), 0);

    // H2: commitOnFinish ignores short <420s sessions, commits >=420s in AUTO mode.
    var rFin = new WarmupReadiness();
    rFin.setSkipStorageForTest(true);
    var cfgAutoFin = new SettingsData();
    cfgAutoFin.readinessMode = ReadinessMode.AUTO;
    cfgAutoFin.hrVt1Cap = 155;
    rFin.configure(cfgAutoFin);
    rFin.setLastBaseTsForTest(0, 1000000);
    for (var mf = 0; mf < 6; mf += 1) {
        rFin.onEval(240 + mf * 10, 240 + mf * 10, 0.98f, 0.5f, false, 135);
    }
    rFin.commitOnFinish(); // maxTimerSec == 290 < 420 -> must NOT commit
    t.num("short session not committed", rFin.getBaseCount(), 0);
    rFin.onEval(450, 450, 0.98f, 0.5f, false, 135);
    rFin.commitOnFinish(); // maxTimerSec == 450 >= 420 -> commits
    t.num("7.5min AUTO session commits", rFin.getBaseCount(), 1);

    // Invalid LAB config (warmupBaseA1 = 0.0f or warmupBaseHr = 0) must
    // report isLabConfigInvalid(), never fall back to CAL 1/3, and never
    // update _baseCount or Storage.
    var rLabBadA1 = new WarmupReadiness();
    rLabBadA1.setSkipStorageForTest(true);
    var cfgLabBadA1 = new SettingsData();
    cfgLabBadA1.readinessMode = ReadinessMode.LAB;
    cfgLabBadA1.warmupBaseA1 = 0.0f;
    cfgLabBadA1.warmupBaseHr = 135;
    cfgLabBadA1.hrVt1Cap = 155;
    rLabBadA1.configure(cfgLabBadA1);
    rLabBadA1.setLastBaseTsForTest(0, 1000000);
    t.num("lab bad a1 invalid", rLabBadA1.isLabConfigInvalid() ? 1 : 0, 1);
    for (var lb = 0; lb < 6; lb += 1) {
        rLabBadA1.onEval(240 + lb * 10, 240 + lb * 10, 0.98f, 0.5f, false, 135);
    }
    t.num("lab bad a1 locked", rLabBadA1.isLocked() ? 1 : 0, 1);
    t.num("lab bad a1 not calibrating", rLabBadA1.isCalibrating() ? 1 : 0, 0);
    t.near("lab bad a1 score FIT_NONE", rLabBadA1.getScore(), Limits.FIT_NONE, 0.001f);
    t.num("lab bad a1 colorCode amber=8", rLabBadA1.colorCode(), 8);
    t.num("lab bad a1 badge",
          rLabBadA1.formatBadge("RDY", "CAL", "LAB CFG").equals("RDY LAB CFG") ? 1 : 0, 1);
    rLabBadA1.onEval(450, 450, 0.98f, 0.5f, false, 135);
    rLabBadA1.commitOnFinish();
    rLabBadA1.commitBaseline();
    t.num("lab bad a1 does not mutate baseCount", rLabBadA1.getBaseCount(), 0);

    var rLabBadHr = new WarmupReadiness();
    rLabBadHr.setSkipStorageForTest(true);
    var cfgLabBadHr = new SettingsData();
    cfgLabBadHr.readinessMode = ReadinessMode.LAB;
    cfgLabBadHr.warmupBaseA1 = 1.00f;
    cfgLabBadHr.warmupBaseHr = 0;
    cfgLabBadHr.hrVt1Cap = 155;
    rLabBadHr.configure(cfgLabBadHr);
    rLabBadHr.setLastBaseTsForTest(0, 1000000);
    t.num("lab bad hr invalid", rLabBadHr.isLabConfigInvalid() ? 1 : 0, 1);
    for (var lh = 0; lh < 6; lh += 1) {
        rLabBadHr.onEval(240 + lh * 10, 240 + lh * 10, 0.98f, 0.5f, false, 135);
    }
    t.num("lab bad hr not calibrating", rLabBadHr.isCalibrating() ? 1 : 0, 0);
    t.near("lab bad hr score FIT_NONE", rLabBadHr.getScore(), Limits.FIT_NONE, 0.001f);
    rLabBadHr.commitBaseline();
    t.num("lab bad hr does not mutate baseCount", rLabBadHr.getBaseCount(), 0);

    // L2 recovery: after slow steep climb, flat terrain resumes & locks
    for (var fl = 0; fl < 8; fl += 1) {
        var df = 96.0f + ((fl + 1) * 25).toFloat();
        r3.onEvalWithTerrain(360 + fl * 10, 360 + fl * 10, 0.96f, 0.5f, false, 135, 9.6f, df, false);
    }
    t.num("recovers and locks on flat", r3.isLocked() ? 1 : 0, 1);

    var r5 = new WarmupReadiness();
    r5.configure(cfg);
    r5.setLastBaseTsForTest(0, 1000000);
    r5.setBaseAltForTest(1800.0f);
    for (var n = 0; n < 6; n += 1) {
        r5.onEvalWithTerrain(240 + n * 10, 240 + n * 10, 0.98f, 0.5f, false, 135, 2150.0f, ((n + 1) * 40).toFloat(), true);
    }
    t.num("acclimatized resident not hypoxic", r5.isHypoxic() ? 1 : 0, 0);

    // Indoor trainer / treadmill (no distance progress) must NOT trigger hypoxia
    var r6 = new WarmupReadiness();
    r6.configure(cfg);
    r6.setBikeProfile(true);
    r6.setLastBaseTsForTest(0, 1000000);
    r6.setBaseAltForTest(100.0f);
    for (var p = 0; p < 6; p += 1) {
        r6.onEvalWithTerrain(240 + p * 10, 240 + p * 10, 0.96f, 0.5f, false, 135, 2150.0f, 0.0f, true);
    }
    t.num("bike profile active", r6.isBikeProfile() ? 1 : 0, 1);
    t.num("indoor virtual altitude not hypoxic", r6.isHypoxic() ? 1 : 0, 0);
    return t.report("warmup_readiness_parity", logger);
}

// Non-RR BLE device triggers timed backoff cooldown instead of permanent
// lockout, and returns to SEARCHING once the cooldown expires.
(:test)
function t_sensor_ble_no_rr_backoff(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var q = new RrQueue();
    var cfg = new SettingsData();
    cfg.sensorMode = SensorMode.BLE;
    var mgr = new SensorManager(q, cfg);
    mgr.startWithoutRadios();

    // 1st non-RR hit: 15 s cooldown, status NO_RR
    mgr.onBleNoRrIntervals();
    t.num("1st hit status NO_RR", mgr.getStatus(), StrapStatus.NO_RR);
    t.num("1st hit cooldown 15s", mgr.getBleNoRrCooldown(), 15);
    for (var i = 0; i < 14; i += 1) {
        mgr.tick();
    }
    t.num("still NO_RR at 14s", mgr.getStatus(), StrapStatus.NO_RR);
    mgr.tick();
    t.num("cooldown expired at 15s", mgr.getBleNoRrCooldown(), 0);
    t.num("resumes SEARCHING", mgr.getStatus(), StrapStatus.SEARCHING);

    // 2nd consecutive non-RR hit: 30 s cooldown
    mgr.onBleNoRrIntervals();
    t.num("2nd hit cooldown 30s", mgr.getBleNoRrCooldown(), 30);

    // 3rd consecutive non-RR hit: 60 s max cooldown
    mgr.onBleNoRrIntervals();
    t.num("3rd hit cooldown 60s", mgr.getBleNoRrCooldown(), 60);

    // Valid BLE RR beat resets backoff counter so next hit starts at 15 s
    mgr.onBleBeat(135, 650.0f);
    t.num("beat clears cooldown", mgr.getBleNoRrCooldown(), 0);
    mgr.onBleNoRrIntervals();
    t.num("reset hit cooldown 15s", mgr.getBleNoRrCooldown(), 15);
    q.pop();
    t.num("disconnect marks gap", q.peekT(), -1);
    mgr.onBleBeat(130, 660.0f);
    t.num("resumed BLE status", mgr.getStatus(), StrapStatus.CONNECTED);
    return t.report("sensor_ble_no_rr_backoff", logger);
}

// LDL' factor cache: consecutive evaluations with the same window beat count
// reuse (_d, _l1). Size changes update the tail and reset clears the cache
// while preserving bit-exact alpha1 parity with research/dfa/dfa_f32.py.
// Expected values: vectors 03 (n = 319) and 04 (n = 258).
(:test)
function t_factorize_cache_hits_and_misses(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var ticks3 = Vectors.load(2)["ticks"] as Array<Number>;
    var ticks4 = Vectors.load(3)["ticks"] as Array<Number>;
    var e = new Alpha1Engine();

    // First evaluation (cache miss: _factN 0 -> 319).
    feedTicks(e, ticks3, 0, 331);
    runEvaluation(e);
    t.num("miss 319: valid", e.isValid() ? 1 : 0, 1);
    t.num("miss 319: window", e.getWindowBeats(), 319);
    t.flt("miss 319: alpha1", e.getAlpha1(), "3f464d3a");

    // Second evaluation with same window beat count on shifted RR data
    // (cache hit: _factN == 319).
    feedTicks(e, ticks3, 331, 25);
    runEvaluation(e);
    t.num("hit 319: valid", e.isValid() ? 1 : 0, 1);
    t.num("hit 319: window", e.getWindowBeats(), 319);
    t.flt("hit 319: alpha1", e.getAlpha1(), "3f653b66");

    // Hard gap preserves _factN = 319; switching to vector 04 changes _en to
    // 258 (cache miss: 319 -> 258).
    e.markGap(-1);
    while (e.clsSize() > 0) {
        e.clsPop();
    }
    feedTicks(e, ticks4, 0, 271);
    runEvaluation(e);
    t.num("miss 258: valid", e.isValid() ? 1 : 0, 1);
    t.num("miss 258: window", e.getWindowBeats(), 258);
    t.flt("miss 258: alpha1", e.getAlpha1(), "3f5258c0");

    // Consecutive evaluation with equal _en = 258 (cache hit: _factN == 258).
    feedTicks(e, ticks4, 271, 25);
    runEvaluation(e);
    t.num("hit 258: valid", e.isValid() ? 1 : 0, 1);
    t.num("hit 258: window", e.getWindowBeats(), 258);
    t.flt("hit 258: alpha1", e.getAlpha1(), "3f64c88a");

    // Growing again must overwrite both old boundary rows.
    e.markGap(-1);
    while (e.clsSize() > 0) {
        e.clsPop();
    }
    feedTicks(e, ticks3, 0, 331);
    runEvaluation(e);
    t.num("grow 319: window", e.getWindowBeats(), 319);
    t.flt("grow 319: alpha1", e.getAlpha1(), "3f464d3a");

    // reset() clears _factN = 0; re-evaluating vector 04 still matches bit-for-bit.
    e.reset();
    feedTicks(e, ticks4, 0, 271);
    runEvaluation(e);
    t.num("post-reset 258: valid", e.isValid() ? 1 : 0, 1);
    t.num("post-reset 258: window", e.getWindowBeats(), 258);
    t.flt("post-reset 258: alpha1", e.getAlpha1(), "3f5258c0");

    return t.report("factorize_cache_hits_and_misses", logger);
}

// Evaluation timestamps can be offset from the wall clock after a reset.
(:test)
function t_bike_alpha_cadence_expiry(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var b = new BikeMetrics();
    var winSec = 180; // 3-minute rolling window
    b.pushAlpha(10, 1.00f);
    b.pushAlpha(20, 0.90f);
    b.pushAlpha(30, 0.80f);
    b.pushAlpha(40, 0.70f);

    // At t = 40..189 (no new evaluations), all 4 entries remain inside 180 s.
    var avgAt180 = b.alphaAvg(180, winSec);
    t.near("t=180 keeps all 4", avgAt180, 0.85f, 0.0001f);
    t.near("t=189 matches t=180", b.alphaAvg(189, winSec), avgAt180, 0.0001f);

    // At t = 190 (next 10 s boundary), the t=10 entry expires (190 - 10 == 180).
    var avgAt190 = b.alphaAvg(190, winSec);
    t.near("t=190 expires t=10", avgAt190, 0.80f, 0.0001f);
    t.near("t=199 matches t=190", b.alphaAvg(199, winSec), avgAt190, 0.0001f);

    // At t = 200, t=20 expires leaving only 2 entries (< ALPHA_WIN_MIN = 3).
    t.near("t=200 drops below ALPHA_WIN_MIN", b.alphaAvg(200, winSec), -1.0f,
           0.001f);

    // Changing alphaAvgMin (e.g. 3m -> 1m) immediately recomputes the window.
    var c = new BikeMetrics();
    for (var s = 10; s <= 70; s += 10) {
        c.pushAlpha(s, (s <= 20) ? 1.20f : 0.80f);
    }
    t.near("3m window includes all 7", c.alphaAvg(80, 180),
           (2.40f + 4.00f) / 7.0f, 0.0001f);
    t.near("1m window excludes t=10,20 at t=80", c.alphaAvg(80, 60), 0.80f,
           0.0001f);
    c.reset();
    c.pushAlpha(13, 1.0f);
    c.pushAlpha(23, 1.0f);
    c.pushAlpha(33, 1.0f);
    t.near("off cadence", c.alphaAvg(72, 60), 1.0f, 0.001f);
    t.near("exact expiry", c.alphaAvg(73, 60), -1.0f, 0.001f);
    return t.report("bike_alpha_cadence_expiry", logger);
}

// Settings.decimal() / parseDecimal(): parses numeric values, dot-decimal
// strings, comma-decimal strings, and whitespace-padded strings; rejects
// non-numeric strings with the fallback value.
(:test)
function t_settings_decimal_parsing(logger as Test.Logger) as Boolean {
    var t = new Tally();
    t.near("float", Settings.parseDecimal(0.75f, 0.0f), 0.75f, 0.0001f);
    t.near("number", Settings.parseDecimal(1, 0.0f), 1.0f, 0.0001f);
    t.near("dot string", Settings.parseDecimal("0.85", 0.0f), 0.85f, 0.0001f);
    t.near("comma string", Settings.parseDecimal("0,85", 0.0f), 0.85f, 0.0001f);
    t.near("padded string", Settings.parseDecimal(" 1.05 ", 0.0f), 1.05f, 0.0001f);
    t.near("padded comma", Settings.parseDecimal("  0,08\t", 0.0f), 0.08f, 0.0001f);
    t.near("leading comma", Settings.parseDecimal(",75", 0.0f), 0.75f, 0.0001f);
    t.near("reject empty", Settings.parseDecimal("", 0.75f), 0.75f, 0.0001f);
    t.near("reject spaces", Settings.parseDecimal("   ", 0.75f), 0.75f, 0.0001f);
    t.near("reject alpha", Settings.parseDecimal("abc", 0.75f), 0.75f, 0.0001f);
    t.near("reject suffix", Settings.parseDecimal("0.85bpm", 0.75f), 0.75f, 0.0001f);
    t.near("reject double dot", Settings.parseDecimal("0.8.5", 0.75f), 0.75f, 0.0001f);
    t.near("reject double comma", Settings.parseDecimal("0,8,5", 0.75f), 0.75f, 0.0001f);
    t.near("reject bare comma", Settings.parseDecimal(",", 0.75f), 0.75f, 0.0001f);
    t.near("reject null", Settings.parseDecimal(null, 0.75f), 0.75f, 0.0001f);
    return t.report("settings_decimal_parsing", logger);
}

(:test)
function t_workout_step_lap(logger as Test.Logger) as Boolean {
    var field = new Alpha1Field(new FitFields(null, true, false));
    var ok = field.checkWorkoutReset();
    field.dispose();
    return ok;
}

// Vector 20 (20_ectopic_mild_gated, Vectors.load is 0-based so index 19)
// sits near 4 % artifacts. The default 3 % gate hides it. Raising the live
// max to 5 % lets the same window through. reset() keeps the raised gate.
// Burst and warmup still hide the value after the artifact limit is raised.
(:test)
function t_live_art_max_pct(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var cfg = new SettingsData();
    t.num("default artMaxPct", cfg.artMaxPct, 3);

    var ticks = Vectors.load(19)["ticks"] as Array<Number>;
    var e = new Alpha1Engine();
    feedTicks(e, ticks, 0, ticks.size());
    runEvaluation(e);
    t.num("default gate: reason", e.getReason(), Alpha1Reason.ARTIFACTS);
    t.num("pair warning", e.isEctopicGated() ? 1 : 0, 1);
    t.num("default gate: not valid", e.isValid() ? 1 : 0, 0);
    t.checks += 1;
    var art = e.getArtifactPct();
    if (!(art >= 3.0f && art < 5.0f)) {
        t.bad("vector 20 artifact % " + art + " is not in [3, 5)");
    }

    e.markGap(1000);
    t.num("gap clears pair warning", e.isEctopicGated() ? 1 : 0, 0);
    e.reset();
    feedTicks(e, ticks, 0, ticks.size());
    e.setArtMaxPct(5.0f);
    runEvaluation(e);
    t.num("raised gate: reason", e.getReason(), Alpha1Reason.OK);
    t.num("pair warning cleared", e.isEctopicGated() ? 1 : 0, 0);
    t.num("raised gate: valid", e.isValid() ? 1 : 0, 1);

    e.reset();
    feedTicks(e, ticks, 0, ticks.size());
    runEvaluation(e);
    t.num("reset keeps raised gate: reason", e.getReason(),
          Alpha1Reason.OK);
    t.num("reset keeps raised gate: valid", e.isValid() ? 1 : 0, 1);

    var w = new Alpha1Engine();
    w.setArtMaxPct(15.0f);
    var warm = Vectors.load(0)["ticks"] as Array<Number>;
    feedTicks(w, warm, 0, warm.size());
    runEvaluation(w);
    t.num("warmup still gates", w.getReason(), Alpha1Reason.WARMUP);
    t.num("warmup: not valid", w.isValid() ? 1 : 0, 0);

    var b = new Alpha1Engine();
    b.setArtMaxPct(15.0f);
    for (var i = 0; i < 260; i += 1) {
        b.addBeat(500.0f);
        while (b.clsSize() > 0) {
            b.clsPop();
        }
    }
    // Three 2000 ms intervals reconstruct as 12 MISSED beats in a row.
    for (var i = 0; i < 3; i += 1) {
        b.addBeat(2000.0f);
        while (b.clsSize() > 0) {
            b.clsPop();
        }
    }
    for (var i = 0; i < 20; i += 1) {
        b.addBeat(500.0f);
        while (b.clsSize() > 0) {
            b.clsPop();
        }
    }
    runEvaluation(b);
    t.num("burst still gates", b.getReason(), Alpha1Reason.BURST);
    t.num("burst: not valid", b.isValid() ? 1 : 0, 0);
    return t.report("live_art_max_pct", logger);
}
