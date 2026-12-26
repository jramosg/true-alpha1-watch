import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;
import Toybox.WatchUi;

// Layout render & font-fit verification across slot geometries (only compiled
// by test.jungle).

function makeTestBikeState(hasPwr as Boolean) as FieldState {
    var st = new FieldState();
    st.sBattery = "Batt";
    st.sArtifacts = "Art";
    st.sLap = "Lap";
    st.sZoneAer = "AER";
    st.sZoneTrn = "TRN";
    st.sZoneAna = "ANA";
    st.sSearching = "Searching";
    st.sWarmup = "Warm-up";
    st.sUnitBpm = "bpm";
    st.sUnitKmh = "km/h";
    st.sWatt = "W";
    st.sAlphaShort = "A1";
    st.sLabelHr = "HR";
    st.sLabelSpeed = "SPD";
    st.sUnitRpm = "rpm";
    st.sUnitPct = "%";
    st.sLabelCadence = "RPM";
    st.bike = true;
    st.hasPower = hasPwr;
    st.valid = true;
    st.alpha1 = 1.03f;
    st.alphaText = "1.03";
    st.trend = 0;
    st.artifactPct = 0.0f;
    st.artifactText = "Art 0%";
    st.hrText = "140";
    st.hrNumeric = true;
    st.hrBpmText = "140 bpm";
    st.wText = hasPwr ? "207" : "140";
    st.wNumeric = true;
    st.wCaption = hasPwr ? "W 3s" : "bpm";
    st.lapAlpha1 = 1.02f;
    st.alphaAvg = 0.97f;
    if (hasPwr) {
        st.bikeCardLabels[0] = "W 3s";
        st.bikeCardVals[0] = "207";
        st.bikeCardColors[0] = 0;
        st.bikeCardNumeric[0] = true;
        st.bikeCardLabels[1] = "HR";
        st.bikeCardVals[1] = "140";
        st.bikeCardColors[1] = 0;
        st.bikeCardNumeric[1] = true;
        st.bikeCardLabels[2] = "Lap W";
        st.bikeCardVals[2] = "208";
        st.bikeCardColors[2] = 0;
        st.bikeCardNumeric[2] = true;
    } else {
        st.bikeCardLabels[0] = "HR";
        st.bikeCardVals[0] = "140";
        st.bikeCardColors[0] = 0;
        st.bikeCardNumeric[0] = true;
        st.bikeCardLabels[1] = "km/h";
        st.bikeCardVals[1] = "31.4";
        st.bikeCardColors[1] = 0;
        st.bikeCardNumeric[1] = true;
        st.bikeCardLabels[2] = "Lap km/h";
        st.bikeCardVals[2] = "30.2";
        st.bikeCardColors[2] = 0;
        st.bikeCardNumeric[2] = true;
    }
    st.bikeCardLabels[3] = "Lap A1";
    st.bikeCardVals[3] = "1.02";
    st.bikeCardColors[3] = 1;
    st.bikeCardNumeric[3] = true;
    st.bikeCardLabels[4] = "A1 3m";
    st.bikeCardVals[4] = "0.97";
    st.bikeCardColors[4] = 2;
    st.bikeCardNumeric[4] = true;
    st.bikeCardLabels[5] = "Art %";
    st.bikeCardVals[5] = "0";
    st.bikeCardColors[5] = 4;
    st.bikeCardNumeric[5] = true;
    st.bikeCardLabels[6] = "RPM";
    st.bikeCardVals[6] = "95";
    st.bikeCardColors[6] = 0;
    st.bikeCardNumeric[6] = true;
    st.updateThresholds();
    st.updateZoneLabels();
    for (var i = 0; i < 40; i += 1) {
        st.pushSpark(0.80f + (i % 7) * 0.05f);
    }
    return st;
}

function makeBmpDc(w as Number, h as Number) as Graphics.BufferedBitmap {
    var opts = { :width => w, :height => h };
    if (Graphics has :createBufferedBitmap) {
        return Graphics.createBufferedBitmap(opts).get()
            as Graphics.BufferedBitmap;
    }
    return new Graphics.BufferedBitmap(opts);
}

function checkCardMetrics(logger as Test.Logger, t as Tally, dc as Graphics.Dc,
                          sw as Number, sh as Number,
                          isRound as Boolean) as Void {
    var minLh = dc.getFontHeight(Graphics.FONT_XTINY);
    var c1H = (sh * 78 / 100) / 4;
    var c1Lh = c1H * 20 / 100;
    if (c1Lh < minLh) { c1Lh = minLh; }
    if (c1Lh > c1H * 45 / 100) { c1Lh = c1H * 45 / 100; }
    var c1Vh = (c1H - c1Lh) * 98 / 100;
    var c1W = (sw * 94 / 100 / 2) * 94 / 100;
    var fCard1W = Layouts.fit(dc, "208", Layouts.NUM_FONTS, c1W, c1Vh);
    var fCard1A = Layouts.fit(dc, "1.03", Layouts.NUM_FONTS, c1W, c1Vh);
    var fCard1Rpm = Layouts.fit(dc, "95", Layouts.NUM_FONTS, c1W, c1Vh);
    var fCard1Art = Layouts.fit(dc, "0", Layouts.NUM_FONTS, c1W, c1Vh);

    var c2H = (sh / 2) / 3;
    var c2Lh = c2H * 20 / 100;
    if (c2Lh < minLh) { c2Lh = minLh; }
    if (c2Lh > c2H * 45 / 100) { c2Lh = c2H * 45 / 100; }
    var c2Vh = (c2H - c2Lh) * 98 / 100;
    var fCard2 = Layouts.fit(dc, "208", Layouts.NUM_FONTS, c1W, c2Vh);
    var sparkH = sh - 4 * c1H - 2;
    var numMildH = dc.getFontHeight(Graphics.FONT_NUMBER_MILD);

    Harness.emit(logger, "A1UI|screen=" + sw + "x" + sh
        + "|xtiny=" + minLh
        + "|tiny=" + dc.getFontHeight(Graphics.FONT_TINY)
        + "|small=" + dc.getFontHeight(Graphics.FONT_SMALL)
        + "|med=" + dc.getFontHeight(Graphics.FONT_MEDIUM)
        + "|large=" + dc.getFontHeight(Graphics.FONT_LARGE)
        + "|nmild=" + numMildH
        + "|nmed=" + dc.getFontHeight(Graphics.FONT_NUMBER_MEDIUM)
        + "|nhot=" + dc.getFontHeight(Graphics.FONT_NUMBER_HOT)
        + "|c1H=" + c1H + "|c1Lh=" + c1Lh + "|c1Vh=" + c1Vh
        + "|card1_208=" + dc.getFontHeight(fCard1W)
        + "(w=" + dc.getTextWidthInPixels("208", fCard1W) + "/" + c1W + ")"
        + "|card1_103=" + dc.getFontHeight(fCard1A)
        + "|card1_95=" + dc.getFontHeight(fCard1Rpm)
        + "|card1_0=" + dc.getFontHeight(fCard1Art)
        + "|card2_208=" + dc.getFontHeight(fCard2)
        + "|sparkH=" + sparkH);

    if (!isRound) {
        var samples = ["208", "1.03", "95", "0"] as Array<String>;
        var fonts = [fCard1W, fCard1A, fCard1Rpm, fCard1Art]
            as Array<Graphics.FontType>;
        for (var i = 0; i < samples.size(); i += 1) {
            t.checks += 1;
            if (dc.getFontHeight(fonts[i]) < numMildH) {
                t.bad("1-Field cell '" + samples[i]
                      + "' below FONT_NUMBER_MILD");
            }
            t.checks += 1;
            if (dc.getTextWidthInPixels(samples[i], fonts[i]) > c1W
                    || dc.getFontHeight(fonts[i]) > c1Vh) {
                t.bad("1-Field cell '" + samples[i] + "' overflows box");
            }
        }
        t.checks += 1;
        if (sparkH < 3 * minLh) {
            t.bad("1-Field sparkline too short for VT1/VT2 labels");
        }
    }
}

function makeTestStates() as Array<FieldState> {
    var stPwr = makeTestBikeState(true);
    var stNoPwr = makeTestBikeState(false);
    var stArt = makeTestBikeState(true);
    stArt.artifactPct = 4.2f;
    stArt.bikeCardVals[5] = "4";
    stArt.bikeCardColors[5] = 4;
    var stBat = makeTestBikeState(true);
    stBat.bikeCardLabels[6] = "Batt %";
    stBat.bikeCardVals[6] = "15";
    stBat.bikeCardColors[6] = 5;
    var stWarm = makeTestBikeState(true);
    stWarm.valid = false;
    stWarm.alphaText = "--";
    stWarm.statusText = "Warm-up 75s";
    stWarm.updateZoneLabels();
    return [stPwr, stNoPwr, stArt, stBat, stWarm] as Array<FieldState>;
}

(:test)
function t_layout_helpers(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var st = makeTestBikeState(true);
    t.num("isNumeric 0", Layouts.isNumericValue("0") ? 1 : 0, 1);
    t.num("isNumeric 95", Layouts.isNumericValue("95") ? 1 : 0, 1);
    t.num("isNumeric 1.03", Layouts.isNumericValue("1.03") ? 1 : 0, 1);
    t.num("isNumeric 208", Layouts.isNumericValue("208") ? 1 : 0, 1);
    t.num("isNumeric --", Layouts.isNumericValue("--") ? 1 : 0, 0);
    t.num("isNumeric 45s", Layouts.isNumericValue("45s") ? 1 : 0, 0);
    t.num("isNumeric 0%", Layouts.isNumericValue("0%") ? 1 : 0, 0);
    t.num("cardInk 5 light red",
          Layouts.cardInk(st, 5, Graphics.COLOR_BLACK, true),
          Layouts.red(true));
    t.num("cardInk 5 dark red",
          Layouts.cardInk(st, 5, Graphics.COLOR_WHITE, false),
          Layouts.red(false));
    t.num("cardInk 6 light green",
          Layouts.cardInk(st, 6, Graphics.COLOR_BLACK, true),
          Layouts.green(true));
    t.num("cardInk 6 dark green",
          Layouts.cardInk(st, 6, Graphics.COLOR_WHITE, false),
          Layouts.green(false));
    t.num("cardInk 7 light blue",
          Layouts.cardInk(st, 7, Graphics.COLOR_BLACK, true),
          Layouts.blue(true));
    t.num("cardInk 7 dark blue",
          Layouts.cardInk(st, 7, Graphics.COLOR_WHITE, false),
          Layouts.blue(false));
    t.num("cardInk 8 light amber",
          Layouts.cardInk(st, 8, Graphics.COLOR_BLACK, true),
          Layouts.amber(true));
    t.num("cardInk 8 dark amber",
          Layouts.cardInk(st, 8, Graphics.COLOR_WHITE, false),
          Layouts.amber(false));

    // Compact single-line slot renders statusText without throwing
    var bmpSmall = makeBmpDc(160, 28);
    var dcSmall = bmpSmall.getDc();
    var lcSmall = new Layouts.LayoutCache(dcSmall, 0);
    st.valid = false;
    st.statusText = "Warm-up 75s";
    st.updateZoneLabels();
    Layouts.putAlphaLine(dcSmall, lcSmall, st, false, 80, 14, 150, 26);
    st.statusText = "";
    st.updateZoneLabels();
    Layouts.putAlphaLine(dcSmall, lcSmall, st, false, 80, 14, 150, 26);
    t.checks += 1;

    // ReadinessAlert renders safely with long detail text and bezel clamping
    var ds = System.getDeviceSettings();
    var bmpAlert = makeBmpDc(ds.screenWidth, ds.screenHeight);
    var alert = new ReadinessAlert(
        "PREPARACIÓN", "88", "ÓPTIMO - CALIDAD",
        "A1 1.04 | 136 lpm | 2150m", Graphics.COLOR_GREEN);
    alert.onUpdate(bmpAlert.getDc());
    t.checks += 1;
    return t.report("layout_helpers", logger);
}

(:test)
function t_layouts_render_and_fonts(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var ds = System.getDeviceSettings();
    var sw = ds.screenWidth;
    var sh = ds.screenHeight;
    var isRound = (ds.screenShape != System.SCREEN_SHAPE_RECTANGLE);
    var slots = [
        [sw, sh],
        [sw, sh / 2],
        [sw, sh / 3],
        [sw, sh / 4],
        [sw / 2, sh / 5]
    ] as Array<Array<Number> >;
    var states = makeTestStates();

    var numSamples = ["208", "1.03", "95", "0"] as Array<String>;
    var txtSamples = ["--", "5:30", "1.03 AER"] as Array<String>;
    var smlSamples = ["A1 AER", "Warm-up 75s", "Lap A1"] as Array<String>;

    for (var i = 0; i < slots.size(); i += 1) {
        var slotW = slots[i][0];
        var slotH = slots[i][1];
        var bmp = makeBmpDc(slotW, slotH);
        var dc = bmp.getDc();
        var lc = new Layouts.LayoutCache(dc, 0);
        if (i == 0) {
            checkCardMetrics(logger, t, dc, sw, sh, isRound);
        }

        // Verify cached font selection and twoLines match uncached versions.
        var boxW = slotW * 94 / 100 / 2;
        var boxH = slotH * 68 / 100;
        for (var k = 0; k < numSamples.size(); k += 1) {
            var fRef = Layouts.fit(dc, numSamples[k], Layouts.NUM_FONTS,
                                   boxW, boxH);
            var fCached = Layouts.NUM_FONTS[Layouts.fitIdx(
                dc, numSamples[k], Layouts.NUM_FONTS, lc.numFontH, boxW, boxH)];
            t.num("slot" + i + " NUM '" + numSamples[k] + "'",
                  fCached == fRef ? 1 : 0, 1);
        }
        for (var k = 0; k < txtSamples.size(); k += 1) {
            var fRef = Layouts.fit(dc, txtSamples[k], Layouts.TXT_FONTS,
                                   boxW, boxH);
            var fCached = Layouts.TXT_FONTS[Layouts.fitIdx(
                dc, txtSamples[k], Layouts.TXT_FONTS, lc.txtFontH, boxW, boxH)];
            t.num("slot" + i + " TXT '" + txtSamples[k] + "'",
                  fCached == fRef ? 1 : 0, 1);
        }
        for (var k = 0; k < smlSamples.size(); k += 1) {
            var fRef = Layouts.fit(dc, smlSamples[k], Layouts.SMALL_FONTS,
                                   boxW, slotH * 30 / 100);
            var fCached = Layouts.SMALL_FONTS[Layouts.fitIdx(
                dc, smlSamples[k], Layouts.SMALL_FONTS, lc.smallFontH,
                boxW, slotH * 30 / 100)];
            t.num("slot" + i + " SMALL '" + smlSamples[k] + "'",
                  fCached == fRef ? 1 : 0, 1);
        }
        t.num("slot" + i + " twoLines parity",
              (Layouts.twoLines(dc, slotH)
               == Layouts.twoLinesCached(lc, slotH)) ? 1 : 0, 1);

        Layouts.draw(dc, states[0], Graphics.COLOR_BLACK, 0);
        for (var j = 0; j < states.size(); j += 1) {
            Layouts.drawWithCache(dc, states[j], Graphics.COLOR_WHITE, 0, lc);
        }
        t.checks += 1;
    }
    return t.report("layouts_render_and_fonts", logger);
}

(:test)
function t_layout_cache_invalidation(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var ds = System.getDeviceSettings();
    var sw = ds.screenWidth;
    var sh = ds.screenHeight;

    var bmp1 = makeBmpDc(sw, sh);
    var dc1 = bmp1.getDc();
    var lc = new Layouts.LayoutCache(dc1, 0);
    var g1 = new Layouts.Geom(sw, sh, 0);
    t.num("init w", lc.w, sw);
    t.num("init h", lc.h, sh);
    t.num("init obscurity", lc.obscurity, 0);
    t.num("init tier", lc.tier, Layouts.tierFor(sw, sh));
    t.num("init top", lc.top, g1.top);
    t.num("init bottom", lc.bottom, g1.bottom);
    t.num("init fullL", lc.fullL, g1.l);
    t.num("init fullR", lc.fullR, g1.r);
    t.num("steady ensure returns false", lc.ensure(dc1, 0) ? 1 : 0, 0);

    // Slot resize invalidates and updates cached geometry.
    var w2 = sw / 2;
    var h2 = sh / 4;
    var bmp2 = makeBmpDc(w2, h2);
    var dc2 = bmp2.getDc();
    t.num("resize ensure returns true", lc.ensure(dc2, 0) ? 1 : 0, 1);
    var g2 = new Layouts.Geom(w2, h2, 0);
    t.num("resized w", lc.w, w2);
    t.num("resized h", lc.h, h2);
    t.num("resized tier", lc.tier, Layouts.tierFor(w2, h2));
    t.num("resized top", lc.top, g2.top);
    t.num("resized bottom", lc.bottom, g2.bottom);
    t.num("resized fullL", lc.fullL, g2.l);
    t.num("resized fullR", lc.fullR, g2.r);
    t.num("post-resize steady returns false", lc.ensure(dc2, 0) ? 1 : 0, 0);

    // Obscurity flag change invalidates and updates bezel bounds.
    var obs = WatchUi.DataField.OBSCURE_TOP | WatchUi.DataField.OBSCURE_LEFT;
    t.num("obscurity ensure returns true", lc.ensure(dc2, obs) ? 1 : 0, 1);
    var g3 = new Layouts.Geom(w2, h2, obs);
    t.num("obscurity updated", lc.obscurity, obs);
    t.num("obscurity top", lc.top, g3.top);
    t.num("obscurity bottom", lc.bottom, g3.bottom);
    t.num("obscurity fullL", lc.fullL, g3.l);
    t.num("obscurity fullR", lc.fullR, g3.r);
    t.num("post-obscurity steady returns false",
          lc.ensure(dc2, obs) ? 1 : 0, 0);

    return t.report("layout_cache_invalidation", logger);
}

function bruteSparkMax(st as FieldState) as Float {
    var m = 0.0f;
    var n = st.sparkCount();
    for (var i = 0; i < n; i += 1) {
        var v = st.sparkAt(i);
        if (v > m) {
            m = v;
        }
    }
    return m;
}

(:test)
function t_fieldstate_spark_max(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var st = new FieldState();
    t.num("empty sparkMax == 0", (st.sparkMax() == 0.0f) ? 1 : 0, 1);

    st.pushSpark(Limits.SPARK_NONE);
    t.num("none-only sparkMax == 0", (st.sparkMax() == 0.0f) ? 1 : 0, 1);

    st.pushSpark(0.85f);
    st.pushSpark(1.45f);
    st.pushSpark(0.90f);
    t.num("initial peak 1.45", (st.sparkMax() == 1.45f) ? 1 : 0, 1);

    // Fill the rest of the ring buffer with 0.80f (so 1.45f stays in slot 2).
    for (var i = 0; i < Limits.SPARK_N - 4; i += 1) {
        st.pushSpark(0.80f);
    }
    t.num("full ring count", st.sparkCount(), Limits.SPARK_N);
    t.num("full ring peak still 1.45",
          (st.sparkMax() == bruteSparkMax(st)) ? 1 : 0, 1);

    // Evict slot 0 (SPARK_NONE) and slot 1 (0.85f): 1.45f is still present.
    st.pushSpark(0.75f);
    st.pushSpark(0.75f);
    t.num("pre-evict peak 1.45", (st.sparkMax() == 1.45f) ? 1 : 0, 1);

    // Evict slot 2 (1.45f): sparkMax must drop to 0.90f.
    st.pushSpark(0.75f);
    t.num("post-evict peak 0.90",
          (st.sparkMax() == bruteSparkMax(st) && st.sparkMax() == 0.90f)
          ? 1 : 0, 1);

    // Evict slot 3 (0.90f): sparkMax must drop to 0.80f.
    st.pushSpark(0.75f);
    t.num("post-evict2 peak 0.80",
          (st.sparkMax() == bruteSparkMax(st) && st.sparkMax() == 0.80f)
          ? 1 : 0, 1);

    // Push a new higher peak after wraparound.
    st.pushSpark(1.60f);
    t.num("new peak 1.60",
          (st.sparkMax() == bruteSparkMax(st) && st.sparkMax() == 1.60f)
          ? 1 : 0, 1);

    // Clear resets count and max.
    st.clearSpark();
    t.num("cleared count", st.sparkCount(), 0);
    t.num("cleared sparkMax == 0", (st.sparkMax() == 0.0f) ? 1 : 0, 1);

    return t.report("fieldstate_spark_max", logger);
}

(:test)
function t_field_state_no_cells(logger as Test.Logger) as Boolean {
    var t = new Tally();
    var stBikePwr = makeTestBikeState(true);
    var stBikeNoPwr = makeTestBikeState(false);
    var stRun = makeTestBikeState(false);
    stRun.bike = false;
    stRun.paceText = "4:35";
    stRun.paceUnit = "/km";
    stRun.sUnitPaceKm = "/km";
    stRun.row2RightText = "Lap 1.02";

    t.num("FieldState has no cells", (stBikePwr has :cells) ? 1 : 0, 0);

    var ds = System.getDeviceSettings();
    var sw = ds.screenWidth;
    var sh = ds.screenHeight;
    var slots = [
        [sw, sh],
        [sw, sh / 2],
        [sw / 2, sh / 5]
    ] as Array<Array<Number> >;
    var states = [stBikePwr, stBikeNoPwr, stRun] as Array<FieldState>;
    for (var i = 0; i < slots.size(); i += 1) {
        var bmp = makeBmpDc(slots[i][0], slots[i][1]);
        var dc = bmp.getDc();
        for (var j = 0; j < states.size(); j += 1) {
            Layouts.draw(dc, states[j], Graphics.COLOR_BLACK, 0);
            t.checks += 1;
        }
    }
    return t.report("field_state_no_cells", logger);
}
