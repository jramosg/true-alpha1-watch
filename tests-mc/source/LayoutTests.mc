import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Test;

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
    st.wText = hasPwr ? "207" : "140";
    st.wCaption = hasPwr ? "W 3s" : "bpm";
    st.lapAlpha1 = 1.02f;
    st.alphaAvg = 0.97f;
    if (hasPwr) {
        st.bikeCardLabels[0] = "W 3s";
        st.bikeCardVals[0] = "207";
        st.bikeCardColors[0] = 0;
        st.bikeCardLabels[1] = "HR";
        st.bikeCardVals[1] = "140";
        st.bikeCardColors[1] = 0;
        st.bikeCardLabels[2] = "Lap W";
        st.bikeCardVals[2] = "208";
        st.bikeCardColors[2] = 0;
    } else {
        st.bikeCardLabels[0] = "HR";
        st.bikeCardVals[0] = "140";
        st.bikeCardColors[0] = 0;
        st.bikeCardLabels[1] = "km/h";
        st.bikeCardVals[1] = "31.4";
        st.bikeCardColors[1] = 0;
        st.bikeCardLabels[2] = "Lap km/h";
        st.bikeCardVals[2] = "30.2";
        st.bikeCardColors[2] = 0;
    }
    st.bikeCardLabels[3] = "Lap A1";
    st.bikeCardVals[3] = "1.02";
    st.bikeCardColors[3] = 1;
    st.bikeCardLabels[4] = "A1 3m";
    st.bikeCardVals[4] = "0.97";
    st.bikeCardColors[4] = 2;
    st.bikeCardLabels[5] = "Art %";
    st.bikeCardVals[5] = "0";
    st.bikeCardColors[5] = 4;
    st.bikeCardLabels[6] = "RPM";
    st.bikeCardVals[6] = "95";
    st.bikeCardColors[6] = 0;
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
    st.valid = false;
    st.statusText = "Warm-up 75s";
    Layouts.putAlphaLine(dcSmall, st, false, 80, 14, 150, 26);
    st.statusText = "";
    Layouts.putAlphaLine(dcSmall, st, false, 80, 14, 150, 26);
    t.checks += 1;

    // ReadinessAlert renders safely with long detail text and bezel clamping
    var ds = System.getDeviceSettings();
    var bmpAlert = makeBmpDc(ds.screenWidth, ds.screenHeight);
    var alert = new ReadinessAlert(
        "PREPARACIÓN", "88", "ÓPTIMO - CALIDAD",
        "A1 1.04 | 136 lpm | 2150m", Graphics.COLOR_GREEN);
    alert.onUpdate(bmpAlert.getDc());
    var alertCfg = new ReadinessAlert(
        "READINESS", "LAB CFG", "CHECK LAB SETTINGS",
        "A1 0.98 | 135 bpm", Graphics.COLOR_YELLOW);
    alertCfg.onUpdate(bmpAlert.getDc());
    t.checks += 1;

    // Compact bike slot 4 preemption: card 6 (Low Battery / Readiness / LAB CFG)
    // > card 5 (Artifact >= 5%) > card 4 (Rolling Alpha1).
    var stP = makeTestBikeState(true);
    stP.sLabelReadiness = "RDY";
    t.num("bike slot4 normal -> 4", Layouts.bikeSlot4Index(stP), 4);
    stP.artifactPct = 5.0f;
    stP.bikeCardVals[5] = "5";
    stP.bikeCardColors[5] = 4;
    t.num("bike slot4 art>=5 -> 5", Layouts.bikeSlot4Index(stP), 5);
    stP.bikeCardLabels[6] = "RDY";
    stP.bikeCardVals[6] = "82";
    stP.bikeCardColors[6] = 7;
    stP.bikeCard6Priority = true;
    t.num("bike slot4 readiness -> 6", Layouts.bikeSlot4Index(stP), 6);
    stP.bikeCardVals[6] = "LAB CFG";
    stP.bikeCardColors[6] = 8;
    t.num("bike slot4 lab cfg -> 6", Layouts.bikeSlot4Index(stP), 6);
    stP.bikeCardLabels[6] = "Batt %";
    stP.bikeCardVals[6] = "15";
    stP.bikeCardColors[6] = 5;
    t.num("bike slot4 low bat -> 6", Layouts.bikeSlot4Index(stP), 6);
    stP.bikeCardLabels[6] = "RPM";
    stP.bikeCardVals[6] = "95";
    stP.bikeCardColors[6] = 0;
    stP.bikeCard6Priority = false;
    stP.artifactPct = 2.0f;
    t.num("bike slot4 restored -> 4", Layouts.bikeSlot4Index(stP), 4);

    // Short Run (!tall) column 3 priority: Low Battery / Readiness / LAB CFG
    // when artifactPct < 5%, otherwise Artifact %.
    var stRun = makeTestBikeState(false);
    stRun.bike = false;
    stRun.paceText = "4:35";
    stRun.paceUnit = "/km";
    stRun.artifactPct = 1.0f;
    stRun.artifactText = "Art 1%";
    stRun.row2RightText = "Lap 1.02";
    stRun.row2RightColor = 0;
    t.num("short run lap -> art", Layouts.useShortRunPriority(stRun) ? 1 : 0, 0);
    stRun.row2RightText = "Batt 15%";
    stRun.row2RightColor = 5;
    t.num("short run low bat -> priority",
          Layouts.useShortRunPriority(stRun) ? 1 : 0, 1);
    stRun.row2RightText = "RDY LAB CFG";
    stRun.row2RightColor = 8;
    t.num("short run lab cfg -> priority",
          Layouts.useShortRunPriority(stRun) ? 1 : 0, 1);
    stRun.artifactPct = 5.5f;
    t.num("short run art>=5 overrides priority",
          Layouts.useShortRunPriority(stRun) ? 1 : 0, 0);

    // Render short Run L slot (!tall) under priority and normal states
    var bmpShortRun = makeBmpDc(ds.screenWidth, ds.screenHeight / 2);
    stRun.artifactPct = 1.0f;
    Layouts.draw(bmpShortRun.getDc(), stRun, Graphics.COLOR_BLACK, 0);
    stRun.artifactPct = 6.0f;
    Layouts.draw(bmpShortRun.getDc(), stRun, Graphics.COLOR_WHITE, 0);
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

    for (var i = 0; i < slots.size(); i += 1) {
        var bmp = makeBmpDc(slots[i][0], slots[i][1]);
        var dc = bmp.getDc();
        if (i == 0) {
            checkCardMetrics(logger, t, dc, sw, sh, isRound);
        }
        Layouts.draw(dc, states[0], Graphics.COLOR_BLACK, 0);
        for (var j = 0; j < states.size(); j += 1) {
            Layouts.draw(dc, states[j], Graphics.COLOR_WHITE, 0);
        }
        t.checks += 1;
    }
    return t.report("layouts_render_and_fonts", logger);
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
