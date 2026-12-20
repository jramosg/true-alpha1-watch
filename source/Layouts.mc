import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

// Drawing for every screen size: three tiers chosen from the size of the
// field slot relative to the screen, everything laid out in fractions of the
// slot (no per-device layout files).
//
//   S  small slot : alpha1 large and coloured, zone marker or reason below
//   M  medium     : alpha1 + heart rate + pace (columns if wide, else stacked)
//   L  large      : M plus artifact %, strap battery and a 10 min sparkline
//                   of alpha1 with the VT1 / VT2 reference lines
//
// With the bike set on (FieldState.bike, an Edge or any bike profile) heart
// rate and pace give way to the cycling cockpit:
//   - Rectangular 1-Field (Edge): 8 equal-size cards in a 4x2 grid above the
//     10 min sparkline (Row 0: alpha1 | power; Row 1: HR | Lap W; Row 2:
//     Lap A1 | A1 Nm; Row 3: Art % | RPM or Batt %). Without a power meter:
//     alpha1 | HR, Speed | Lap Speed, Lap A1 | A1 Nm, Art % | RPM or Batt %.
//   - Rectangular 2-Fields (Edge): 6 equal-size cards in a 3x2 grid (top 3 rows
//     without squashing the sparkline).
//   - Round L / M / S: adaptive hero + 2x2 or 1x2 cards, or alpha1 + power/HR.
//
// Colour is never the only cue: the zone is also printed (AER / TRN / ANA,
// followed by ~ when a sharp heart-rate change inside the window may have
// inflated the value) and an invalid alpha1 is "--" with the reason.
module Layouts {
    const TIER_S = 0;
    const TIER_M = 1;
    const TIER_L = 2;

    const SPARK_MIN = 0.2f;
    const SPARK_MAX = 1.4f;

    // Biggest first; the first one that fits the box is used. The digit
    // fonts look best but are large, so smaller text fonts follow them for
    // narrow slots.
    const NUM_FONTS = [
        Graphics.FONT_NUMBER_THAI_HOT, Graphics.FONT_NUMBER_HOT,
        Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_NUMBER_MILD,
        Graphics.FONT_MEDIUM, Graphics.FONT_SMALL, Graphics.FONT_TINY,
        Graphics.FONT_XTINY
    ];
    const TXT_FONTS = [
        Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL,
        Graphics.FONT_TINY, Graphics.FONT_XTINY
    ];
    const SMALL_FONTS = [
        Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY
    ];

    // Where the slot sits on the screen, so a band of rows can be limited to
    // what the round bezel leaves visible. The position follows from the
    // OBSCURE_* flags (a slot touching the top edge sits at y = 0, and so on;
    // an unflagged axis is assumed centred).
    class Geom {
        public var l as Number = 0;  // result of band(): usable x range
        public var r as Number = 0;  // in slot coordinates
        public var top as Number = 0;     // rows with at least half the
        public var bottom as Number = 0;  // slot width visible: top..bottom

        private var _w as Number;
        private var _ox as Number = 0;
        private var _oy as Number = 0;
        private var _round as Boolean;
        private var _cx as Number;
        private var _cy as Number;
        private var _rad as Number;

        public function initialize(w as Number, h as Number, flags as Number) {
            var ds = System.getDeviceSettings();
            var sw = ds.screenWidth;
            var sh = ds.screenHeight;
            _w = w;
            _round = (ds.screenShape == System.SCREEN_SHAPE_ROUND
                      || ds.screenShape == System.SCREEN_SHAPE_SEMI_ROUND);
            _cx = sw / 2;
            _cy = sh / 2;
            _rad = sw / 2 - 2;
            var atLeft = (flags & WatchUi.DataField.OBSCURE_LEFT) != 0;
            var atRight = (flags & WatchUi.DataField.OBSCURE_RIGHT) != 0;
            var atTop = (flags & WatchUi.DataField.OBSCURE_TOP) != 0;
            var atBottom = (flags & WatchUi.DataField.OBSCURE_BOTTOM) != 0;
            _ox = (atLeft && !atRight) ? 0
                : ((atRight && !atLeft) ? sw - w : (sw - w) / 2);
            _oy = (atTop && !atBottom) ? 0
                : ((atBottom && !atTop) ? sh - h : (sh - h) / 2);
            top = 0;
            bottom = h;
            if (_round) {
                while (top < h / 2 && visible(top) < w / 2) {
                    top += 2;
                }
                while (bottom > h / 2 && visible(bottom - 1) < w / 2) {
                    bottom -= 2;
                }
            }
            band(top, bottom);
        }

        // Width of the slot row y (slot coordinates) that the bezel leaves.
        private function visible(y as Number) as Number {
            var dy = (_oy + y - _cy).abs();
            if (dy >= _rad) {
                return 0;
            }
            var half = Math.sqrt(_rad * _rad - dy * dy).toNumber();
            var xa = _cx - half - _ox;
            var xb = _cx + half - _ox;
            return ((xb > _w) ? _w : xb) - ((xa < 0) ? 0 : xa);
        }

        public function isRound() as Boolean {
            return _round;
        }

        // Sets l and r to the x range of the slot that is visible over the
        // whole height y0..y1 (slot coordinates), less a small margin.
        public function band(y0 as Number, y1 as Number) as Void {
            var xa = 0;
            var xb = _w;
            if (_round) {
                var dy0 = (_oy + y0 - _cy).abs();
                var dy1 = (_oy + y1 - _cy).abs();
                var dy = (dy0 > dy1) ? dy0 : dy1;
                var half = 0;
                if (dy < _rad) {
                    half = Math.sqrt(_rad * _rad - dy * dy).toNumber();
                }
                xa = _cx - half - _ox;
                xb = _cx + half - _ox;
                xa = (xa < 0) ? 0 : xa;
                xb = (xb > _w) ? _w : xb;
            }
            var m = _w * 3 / 100;
            l = xa + m;
            r = xb - m;
            if (r < l) {
                l = _w / 2;
                r = l;
            }
        }
    }

    // Tier from the slot size as a share of the screen.
    function tierForDims(w as Number, h as Number,
                         sw as Number, sh as Number) as Number {
        var wp = w * 100 / sw;
        var hp = h * 100 / sh;
        if (hp >= 45 && wp >= 55) {
            return TIER_L;
        }
        if ((hp >= 28 && wp >= 45) || (hp >= 20 && wp >= 80)) {
            return TIER_M;
        }
        return TIER_S;
    }

    function tierFor(w as Number, h as Number) as Number {
        var ds = System.getDeviceSettings();
        return tierForDims(w, h, ds.screenWidth, ds.screenHeight);
    }

    // Invariant slot geometry, font metrics, and round-bezel bands populated in
    // onLayout(dc) and reused on every 1 Hz onUpdate(dc) frame without retaining
    // any Graphics.Dc reference.
    class LayoutCache {
        public var w as Number = 0;
        public var h as Number = 0;
        public var obscurity as Number = -1;
        public var screenWidth as Number = 0;
        public var screenHeight as Number = 0;
        public var isRound as Boolean = false;
        public var tier as Number = TIER_S;
        public var top as Number = 0;
        public var bottom as Number = 0;
        public var usableH as Number = 0;

        // Cached dc.getFontHeight() tables matching NUM_FONTS, TXT_FONTS,
        // and SMALL_FONTS indices.
        public var numFontH as Array<Number> =
            [0, 0, 0, 0, 0, 0, 0, 0] as Array<Number>;
        public var txtFontH as Array<Number> =
            [0, 0, 0, 0, 0] as Array<Number>;
        public var smallFontH as Array<Number> =
            [0, 0, 0] as Array<Number>;
        public var xtinyH as Number = 0;
        public var tinyH as Number = 0;
        public var colMin as Number = 0;
        public var sparkLblW as Number = 0;

        // Derived slot flags and dimensions.
        public var bikeWideS as Boolean = false;
        public var bikeMTwoCardRows as Boolean = false;
        public var bikeLRows as Number = 4;
        public var lTr as Number = 0;
        public var lTall as Boolean = false;
        public var lAh as Number = 0;

        // Precomputed band() [l, r] intervals for every invariant region.
        public var fullL as Number = 0;
        public var fullR as Number = 0;
        public var mTopL as Number = 0;
        public var mTopR as Number = 0;
        public var mBotL as Number = 0;
        public var mBotR as Number = 0;
        public var bikeMTopL as Number = 0;
        public var bikeMTopR as Number = 0;
        public var bikeMBotL as Number = 0;
        public var bikeMBotR as Number = 0;
        public var bikeLRHeroL as Number = 0;
        public var bikeLRHeroR as Number = 0;
        public var bikeLRRow0L as Number = 0;
        public var bikeLRRow0R as Number = 0;
        public var bikeLRRow1L as Number = 0;
        public var bikeLRRow1R as Number = 0;
        public var bikeLRSparkL as Number = 0;
        public var bikeLRSparkR as Number = 0;
        public var bikeLSparkL as Number = 0;
        public var bikeLSparkR as Number = 0;
        public var lHeroL as Number = 0;
        public var lHeroR as Number = 0;
        public var lRow0L as Number = 0;
        public var lRow0R as Number = 0;
        public var lRow1L as Number = 0;
        public var lRow1R as Number = 0;
        public var lSparkL as Number = 0;
        public var lSparkR as Number = 0;

        private var _ox as Number = 0;
        private var _oy as Number = 0;
        private var _cx as Number = 0;
        private var _cy as Number = 0;
        private var _rad as Number = 0;
        private var _bl as Number = 0;
        private var _br as Number = 0;

        public function initialize(dc as Graphics.Dc, flags as Number) {
            update(dc, flags);
        }

        // Recomputes the cache only if width, height, or obscurity changed.
        // Returns true if recomputed.
        public function ensure(dc as Graphics.Dc, flags as Number) as Boolean {
            if (dc.getWidth() == w && dc.getHeight() == h
                    && flags == obscurity) {
                return false;
            }
            update(dc, flags);
            return true;
        }

        public function update(dc as Graphics.Dc, flags as Number) as Void {
            w = dc.getWidth();
            h = dc.getHeight();
            obscurity = flags;

            var ds = System.getDeviceSettings();
            screenWidth = ds.screenWidth;
            screenHeight = ds.screenHeight;
            isRound = (ds.screenShape == System.SCREEN_SHAPE_ROUND
                       || ds.screenShape == System.SCREEN_SHAPE_SEMI_ROUND);
            tier = tierForDims(w, h, screenWidth, screenHeight);

            var i = 0;
            for (i = 0; i < NUM_FONTS.size(); i += 1) {
                numFontH[i] = dc.getFontHeight(NUM_FONTS[i]);
            }
            for (i = 0; i < TXT_FONTS.size(); i += 1) {
                txtFontH[i] = dc.getFontHeight(TXT_FONTS[i]);
            }
            for (i = 0; i < SMALL_FONTS.size(); i += 1) {
                smallFontH[i] = dc.getFontHeight(SMALL_FONTS[i]);
            }
            tinyH = smallFontH[1];
            xtinyH = smallFontH[2];
            colMin = dc.getTextWidthInPixels("5:55", Graphics.FONT_XTINY);
            sparkLblW = dc.getTextWidthInPixels("0.75", Graphics.FONT_XTINY)
                + 4;

            _cx = screenWidth / 2;
            _cy = screenHeight / 2;
            _rad = screenWidth / 2 - 2;
            var atLeft = (flags & WatchUi.DataField.OBSCURE_LEFT) != 0;
            var atRight = (flags & WatchUi.DataField.OBSCURE_RIGHT) != 0;
            var atTop = (flags & WatchUi.DataField.OBSCURE_TOP) != 0;
            var atBottom = (flags & WatchUi.DataField.OBSCURE_BOTTOM) != 0;
            _ox = (atLeft && !atRight) ? 0
                : ((atRight && !atLeft) ? screenWidth - w
                   : (screenWidth - w) / 2);
            _oy = (atTop && !atBottom) ? 0
                : ((atBottom && !atTop) ? screenHeight - h
                   : (screenHeight - h) / 2);

            top = 0;
            bottom = h;
            if (isRound) {
                while (top < h / 2 && visible(top) < w / 2) {
                    top += 2;
                }
                while (bottom > h / 2 && visible(bottom - 1) < w / 2) {
                    bottom -= 2;
                }
            }
            usableH = bottom - top;

            calcBand(top, bottom);
            fullL = _bl;
            fullR = _br;
            bikeWideS = (w * 100 >= screenWidth * 70 && w >= usableH * 2);
            bikeMTwoCardRows = (usableH >= xtinyH * 5);
            bikeLRows = (usableH * 100 < screenHeight * 75) ? 3 : 4;

            if (tier == TIER_M) {
                var mTh = usableH * 56 / 100;
                calcBand(top, top + mTh);
                mTopL = _bl;
                mTopR = _br;
                calcBand(top + mTh, bottom);
                mBotL = _bl;
                mBotR = _br;

                var bmTh = usableH * 42 / 100;
                calcBand(top, top + bmTh);
                bikeMTopL = _bl;
                bikeMTopR = _br;
                calcBand(top + bmTh, bottom);
                bikeMBotL = _bl;
                bikeMBotR = _br;
            } else if (tier == TIER_L) {
                lTr = tinyH;
                if (lTr * 3 > usableH * 2 / 5) {
                    lTr = xtinyH;
                }
                lTall = (usableH >= lTr * 13 / 2);
                var lRows = lTall ? 2 : 1;
                lAh = (usableH - lRows * lTr) * 52 / 100;
                calcBand(top, top + lAh);
                lHeroL = _bl;
                lHeroR = _br;
                var ly = top + lAh;
                calcBand(ly, ly + lTr);
                lRow0L = _bl;
                lRow0R = _br;
                if (lTall) {
                    calcBand(ly + lTr, ly + 2 * lTr);
                    lRow1L = _bl;
                    lRow1R = _br;
                }
                calcBand(ly + lRows * lTr + 2, bottom);
                lSparkL = _bl;
                lSparkR = _br;

                if (isRound) {
                    var bah = usableH * 30 / 100;
                    calcBand(top, top + bah);
                    bikeLRHeroL = _bl;
                    bikeLRHeroR = _br;
                    var bgh = usableH * 42 / 100;
                    var brh = bgh / 2;
                    var by = top + bah;
                    calcBand(by, by + brh);
                    bikeLRRow0L = _bl;
                    bikeLRRow0R = _br;
                    calcBand(by + brh, by + 2 * brh);
                    bikeLRRow1L = _bl;
                    bikeLRRow1R = _br;
                    calcBand(by + bgh + 2, bottom);
                    bikeLRSparkL = _bl;
                    bikeLRSparkR = _br;
                } else if (bikeLRows == 4) {
                    var brh4 = (usableH * 78 / 100) / 4;
                    var by4 = top + 4 * brh4;
                    calcBand(by4 + 2, bottom);
                    bikeLSparkL = _bl;
                    bikeLSparkR = _br;
                }
            }
        }

        private function visible(y as Number) as Number {
            var dy = (_oy + y - _cy).abs();
            if (dy >= _rad) {
                return 0;
            }
            var half = Math.sqrt(_rad * _rad - dy * dy).toNumber();
            var xa = _cx - half - _ox;
            var xb = _cx + half - _ox;
            return ((xb > w) ? w : xb) - ((xa < 0) ? 0 : xa);
        }

        private function calcBand(y0 as Number, y1 as Number) as Void {
            var xa = 0;
            var xb = w;
            if (isRound) {
                var dy0 = (_oy + y0 - _cy).abs();
                var dy1 = (_oy + y1 - _cy).abs();
                var dy = (dy0 > dy1) ? dy0 : dy1;
                var half = 0;
                if (dy < _rad) {
                    half = Math.sqrt(_rad * _rad - dy * dy).toNumber();
                }
                xa = _cx - half - _ox;
                xb = _cx + half - _ox;
                xa = (xa < 0) ? 0 : xa;
                xb = (xb > w) ? w : xb;
            }
            var m = w * 3 / 100;
            _bl = xa + m;
            _br = xb - m;
            if (_br < _bl) {
                _bl = w / 2;
                _br = _bl;
            }
        }
    }

    function green(light as Boolean) as Number {
        return light ? 0x008F3C : 0x00E676;
    }

    function blue(light as Boolean) as Number {
        return light ? 0x0066CC : 0x40C4FF;
    }

    function amber(light as Boolean) as Number {
        return light ? 0xC77700 : 0xFFB300;
    }

    function red(light as Boolean) as Number {
        return light ? 0xD32F2F : 0xFF5252;
    }

    function grey(light as Boolean) as Number {
        return light ? 0x707070 : 0x9E9E9E;
    }

    function divider(light as Boolean) as Number {
        return light ? 0xCCCCCC : 0x383838;
    }

    function artifactInk(st as FieldState, fg as Number, light as Boolean)
            as Number {
        if (st.artifactPct >= 3.0f) {
            return red(light);
        }
        if (st.artifactPct >= 1.5f) {
            return amber(light);
        }
        return fg;
    }

    function cardInk(st as FieldState, code as Number, fg as Number,
                     light as Boolean) as Number {
        if (code == 1) {
            return (st.lapAlpha1 >= 0.0f)
                ? colorFor(st.lapAlpha1, st, light) : grey(light);
        }
        if (code == 2) {
            return (st.alphaAvg >= 0.0f)
                ? colorFor(st.alphaAvg, st, light) : grey(light);
        }
        if (code == 3) {
            return grey(light);
        }
        if (code == 4) {
            return artifactInk(st, fg, light);
        }
        if (code == 5) {
            return red(light);
        }
        if (code == 6) {
            return green(light);
        }
        if (code == 7) {
            return blue(light);
        }
        if (code == 8) {
            return amber(light);
        }
        return fg;
    }

    function colorFor(a as Float, st as FieldState, light as Boolean)
            as Number {
        if (a >= st.vt1) {
            return light ? 0x008F3C : 0x00E676;
        }
        if (a >= st.vt2) {
            return light ? 0xC77700 : 0xFFB300;
        }
        return light ? 0xD32F2F : 0xFF5252;
    }

    function zoneText(st as FieldState) as String {
        if (!st.valid) {
            return st.statusText;
        }
        var z = (st.alpha1 >= st.vt1) ? st.sZoneAer
            : ((st.alpha1 >= st.vt2) ? st.sZoneTrn : st.sZoneAna);
        return st.transitional ? z + "~" : z;
    }

    function fit(dc as Graphics.Dc, s as String,
                 fonts as Array<Graphics.FontType>, maxW as Number,
                 maxH as Number) as Graphics.FontType {
        var last = fonts.size() - 1;
        for (var i = 0; i < last; i += 1) {
            var f = fonts[i];
            if (dc.getFontHeight(f) <= maxH
                    && dc.getTextWidthInPixels(s, f) <= maxW) {
                return f;
            }
        }
        return fonts[last];
    }

    // Same font selection as fit(), reading cached heights from LayoutCache.
    // Returns the index into `fonts` (and `heights`) so callers can reuse
    // `heights[idx]` without calling dc.getFontHeight().
    function fitIdx(dc as Graphics.Dc, s as String,
                    fonts as Array<Graphics.FontType>,
                    heights as Array<Number>,
                    maxW as Number, maxH as Number) as Number {
        var last = fonts.size() - 1;
        for (var i = 0; i < last; i += 1) {
            if (heights[i] <= maxH
                    && dc.getTextWidthInPixels(s, fonts[i]) <= maxW) {
                return i;
            }
        }
        return last;
    }

    function put(dc as Graphics.Dc, x as Number, y as Number,
                 font as Graphics.FontType, s as String) as Void {
        dc.drawText(x, y, font, s,
                    Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // The alpha1 value (or "--") centred in a box; returns the width drawn.
    function putAlpha(dc as Graphics.Dc, lc as LayoutCache, st as FieldState,
                      light as Boolean, cx as Number, cy as Number,
                      maxW as Number, maxH as Number) as Number {
        var s = st.valid ? st.alphaText : "--";
        var fonts = st.valid ? NUM_FONTS : TXT_FONTS;
        var heights = st.valid ? lc.numFontH : lc.txtFontH;
        var font = fonts[fitIdx(dc, s, fonts, heights, maxW, maxH)];
        dc.setColor(st.valid ? colorFor(st.alpha1, st, light) : grey(light),
                    Graphics.COLOR_TRANSPARENT);
        put(dc, cx, cy, font, s);
        return dc.getTextWidthInPixels(s, font);
    }

    // Small vector trend glyph (^, v, or -) so every watch renders it
    // cleanly without relying on Unicode font coverage.
    function drawTrend(dc as Graphics.Dc, cx as Number, cy as Number,
                       h as Number, dir as Number) as Void {
        var r = h * 26 / 100;
        if (r < 3) {
            r = 3;
        }
        dc.setPenWidth(2);
        if (dir > 0) {
            dc.drawLine(cx, cy + r, cx, cy - r);
            dc.drawLine(cx - r, cy, cx, cy - r);
            dc.drawLine(cx + r, cy, cx, cy - r);
        } else if (dir < 0) {
            dc.drawLine(cx, cy - r, cx, cy + r);
            dc.drawLine(cx - r, cy, cx, cy + r);
            dc.drawLine(cx + r, cy, cx, cy + r);
        } else {
            dc.drawLine(cx - r, cy, cx + r, cy);
        }
        dc.setPenWidth(1);
    }

    // The zone marker (or the reason) centred in a box, with trend arrow.
    function putZone(dc as Graphics.Dc, lc as LayoutCache, st as FieldState,
                     light as Boolean, cx as Number, cy as Number,
                     maxW as Number, maxH as Number) as Void {
        var s = st.zoneLabel;
        if (s.length() > 0) {
            dc.setColor(st.valid ? colorFor(st.alpha1, st, light) : grey(light),
                        Graphics.COLOR_TRANSPARENT);
            var idx = fitIdx(dc, s, SMALL_FONTS, lc.smallFontH, maxW, maxH);
            var font = SMALL_FONTS[idx];
            if (st.valid && st.trend >= -1) {
                var fh = lc.smallFontH[idx];
                var tw = dc.getTextWidthInPixels(s, font);
                var aw = fh * 6 / 10;
                if (aw < 6) {
                    aw = 6;
                }
                var gap = 4;
                if (tw + gap + aw <= maxW) {
                    var left = cx - (tw + gap + aw) / 2;
                    dc.drawText(left, cy, font, s,
                                Graphics.TEXT_JUSTIFY_LEFT
                                | Graphics.TEXT_JUSTIFY_VCENTER);
                    drawTrend(dc, left + tw + gap + aw / 2, cy, fh, st.trend);
                    return;
                }
            }
            put(dc, cx, cy, font, s);
        }
    }

    // A box holds a value over a caption only if it is tall enough for two
    // lines of the smallest font; on high-resolution screens that is a lot
    // more pixels than on a 260 px one.
    function twoLines(dc as Graphics.Dc, h as Number) as Boolean {
        return h >= dc.getFontHeight(Graphics.FONT_XTINY) * 12 / 5;
    }

    function twoLinesCached(lc as LayoutCache, h as Number) as Boolean {
        return h >= lc.xtinyH * 12 / 5;
    }

    // One line "0.84 AER" (or just the value when that does not fit), or the
    // active status text when invalid (falling back to "--" only if empty).
    function putAlphaLine(dc as Graphics.Dc, lc as LayoutCache,
                          st as FieldState, light as Boolean,
                          cx as Number, cy as Number,
                          maxW as Number, maxH as Number) as Void {
        var s = st.valid
            ? st.alphaLineText
            : ((st.statusText.length() > 0) ? st.statusText : "--");
        var font = TXT_FONTS[fitIdx(dc, s, TXT_FONTS, lc.txtFontH, maxW, maxH)];
        if (dc.getTextWidthInPixels(s, font) > maxW) {
            putAlpha(dc, lc, st, light, cx, cy, maxW, maxH);
            return;
        }
        dc.setColor(st.valid ? colorFor(st.alpha1, st, light) : grey(light),
                    Graphics.COLOR_TRANSPARENT);
        put(dc, cx, cy, font, s);
    }

    // True only when s contains strictly digits and '.' so Garmin bitmap
    // NUMBER fonts never drop '-', 's', or '%'.
    function isNumericValue(s as String) as Boolean {
        var n = s.length();
        if (n == 0) {
            return false;
        }
        var chars = s.toCharArray();
        for (var i = 0; i < n; i += 1) {
            var c = chars[i];
            if (!((c >= '0' && c <= '9') || c == '.')) {
                return false;
            }
        }
        return true;
    }

    // Two-line metric card: compact muted label on top, LARGE value below.
    function putCard(dc as Graphics.Dc, lc as LayoutCache, label as String,
                     val as String, isNumeric as Boolean, valColor as Number,
                     light as Boolean, cx as Number, t as Number, w as Number,
                     h as Number) as Void {
        var minLh = lc.xtinyH;
        var lh = h * 20 / 100;
        if (lh < minLh) {
            lh = minLh;
        }
        var maxLh = h * 45 / 100;
        if (lh > maxLh) {
            lh = maxLh;
        }
        var vh = h - lh;
        var maxW = w * 94 / 100;
        dc.setColor(grey(light), Graphics.COLOR_TRANSPARENT);
        var lIdx = fitIdx(dc, label, SMALL_FONTS, lc.smallFontH, maxW, lh);
        put(dc, cx, t + lh / 2 + 1, SMALL_FONTS[lIdx], label);
        dc.setColor(valColor, Graphics.COLOR_TRANSPARENT);
        var fonts = isNumeric ? NUM_FONTS : TXT_FONTS;
        var heights = isNumeric ? lc.numFontH : lc.txtFontH;
        var vIdx = fitIdx(dc, val, fonts, heights, maxW, vh * 98 / 100);
        put(dc, cx, t + lh + vh / 2, fonts[vIdx], val);
    }

    // Live alpha1 card sharing exact putCard geometry so Row 0 baselines align.
    function putAlphaCard(dc as Graphics.Dc, lc as LayoutCache,
                          st as FieldState, light as Boolean,
                          cx as Number, t as Number, w as Number, h as Number)
            as Void {
        var lh = h * 20 / 100;
        var fh = lc.xtinyH;
        if (lh < fh) {
            lh = fh;
        }
        if (lh > h * 45 / 100) {
            lh = h * 45 / 100;
        }
        var maxW = w * 94 / 100;
        var cy = t + lh / 2 + 1;
        if (st.valid) {
            dc.setColor(colorFor(st.alpha1, st, light),
                        Graphics.COLOR_TRANSPARENT);
            var lbl = st.alphaZoneLabel;
            var idx = fitIdx(dc, lbl, SMALL_FONTS, lc.smallFontH, maxW, lh);
            var font = SMALL_FONTS[idx];
            var drewTrend = false;
            if (st.trend >= -1) {
                fh = lc.smallFontH[idx];
                var tw = dc.getTextWidthInPixels(lbl, font);
                var aw = fh * 6 / 10;
                if (aw < 6) {
                    aw = 6;
                }
                if (tw + 3 + aw > maxW) {
                    lbl = st.zoneLabel;
                    idx = fitIdx(dc, lbl, SMALL_FONTS, lc.smallFontH, maxW, lh);
                    font = SMALL_FONTS[idx];
                    fh = lc.smallFontH[idx];
                    tw = dc.getTextWidthInPixels(lbl, font);
                    aw = fh * 6 / 10;
                    if (aw < 6) {
                        aw = 6;
                    }
                }
                if (tw + 3 + aw <= maxW) {
                    var left = cx - (tw + 3 + aw) / 2;
                    dc.drawText(left, cy, font, lbl,
                                Graphics.TEXT_JUSTIFY_LEFT
                                | Graphics.TEXT_JUSTIFY_VCENTER);
                    drawTrend(dc, left + tw + 3 + aw / 2, cy, fh, st.trend);
                    drewTrend = true;
                }
            }
            if (!drewTrend) {
                put(dc, cx, cy, font, lbl);
            }
        } else if (st.statusText.length() > 0) {
            dc.setColor(grey(light), Graphics.COLOR_TRANSPARENT);
            var sIdx = fitIdx(dc, st.statusText, SMALL_FONTS, lc.smallFontH,
                              maxW, lh);
            put(dc, cx, cy, SMALL_FONTS[sIdx], st.statusText);
        }
        var s = st.valid ? st.alphaText : "--";
        var fonts = st.valid ? NUM_FONTS : TXT_FONTS;
        var heights = st.valid ? lc.numFontH : lc.txtFontH;
        dc.setColor(st.valid ? colorFor(st.alpha1, st, light) : grey(light),
                    Graphics.COLOR_TRANSPARENT);
        var aIdx = fitIdx(dc, s, fonts, heights, maxW, (h - lh) * 98 / 100);
        put(dc, cx, t + lh + (h - lh) / 2, fonts[aIdx], s);
    }

    // alpha1 over its marker/reason in the box (cx = centre, t..t+h), or on
    // one line when the box is too short for two.
    function putAlphaBox(dc as Graphics.Dc, lc as LayoutCache,
                         st as FieldState, light as Boolean,
                         cx as Number, t as Number, w as Number, h as Number)
            as Void {
        if (twoLinesCached(lc, h)) {
            var vh = h * 68 / 100;
            putAlpha(dc, lc, st, light, cx, t + vh / 2, w, vh * 94 / 100);
            putZone(dc, lc, st, light, cx, t + vh + (h - vh) / 2, w, h - vh);
        } else {
            putAlphaLine(dc, lc, st, light, cx, t + h / 2, w, h * 94 / 100);
        }
    }

    // The same across the visible width [l, r] of the rows t..t+h. Used by S,
    // tall M and the top of L when alpha1 is "--".
    function putAlphaBlock(dc as Graphics.Dc, lc as LayoutCache,
                           st as FieldState, light as Boolean,
                           l as Number, r as Number,
                           t as Number, h as Number) as Void {
        putAlphaBox(dc, lc, st, light, (l + r) / 2, t, r - l, h);
    }

    // A value with a small caption under it (no caption in a short box).
    function putValue(dc as Graphics.Dc, lc as LayoutCache, fg as Number,
                      light as Boolean, cx as Number, top as Number,
                      w as Number, h as Number, value as String,
                      isNumeric as Boolean, caption as String) as Void {
        var two = twoLinesCached(lc, h);
        var vh = two ? h * 68 / 100 : h;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        var fonts = isNumeric ? NUM_FONTS : TXT_FONTS;
        var heights = isNumeric ? lc.numFontH : lc.txtFontH;
        var vIdx = fitIdx(dc, value, fonts, heights, w * 88 / 100,
                          vh * 94 / 100);
        put(dc, cx, top + vh / 2, fonts[vIdx], value);
        if (two) {
            dc.setColor(grey(light), Graphics.COLOR_TRANSPARENT);
            var cIdx = fitIdx(dc, caption, SMALL_FONTS, lc.smallFontH,
                              w * 88 / 100, h - vh);
            put(dc, cx, top + vh + (h - vh) / 2, SMALL_FONTS[cIdx], caption);
        }
    }

    function drawS(dc as Graphics.Dc, lc as LayoutCache, st as FieldState,
                   fg as Number, light as Boolean) as Void {
        var t = lc.top;
        var h = lc.usableH;
        if (st.bike && lc.bikeWideS) {
            // A wide, short slot (a bike computer's 4-5 field full-width row):
            // alpha1 and the power (or HR if no power) side by side.
            var uw = lc.fullR - lc.fullL;
            var aw = uw * 56 / 100;
            putAlphaBox(dc, lc, st, light, lc.fullL + aw / 2, t, aw, h);
            putValue(dc, lc, fg, light, lc.fullL + aw + (uw - aw) / 2, t,
                     uw - aw, h, st.wText, st.wNumeric,
                     st.hasPower ? st.wCaption : st.sUnitBpm);
            return;
        }
        putAlphaBlock(dc, lc, st, light, lc.fullL, lc.fullR, t, h);
    }

    // Cards for Bike M inside [x, x+w] x [t, t+h]: 2x2 when tall enough,
    // else 1x2 (slots 0..3: W/HR, HR/SPD, Lap W/Lap SPD, Lap A1).
    function putBikeMCards(dc as Graphics.Dc, lc as LayoutCache,
                           st as FieldState, fg as Number, light as Boolean,
                           x as Number, w as Number, t as Number, h as Number,
                           twoCardRows as Boolean) as Void {
        var cw = w / 2;
        dc.setPenWidth(1);
        dc.setColor(divider(light), Graphics.COLOR_TRANSPARENT);
        dc.drawLine(x + cw, t + 4, x + cw, t + h - 4);
        if (twoCardRows) {
            var rh = h / 2;
            dc.drawLine(x + 4, t + rh, x + w - 4, t + rh);
            for (var r = 0; r < 2; r += 1) {
                for (var c = 0; c < 2; c += 1) {
                    var idx = r * 2 + c;
                    putCard(dc, lc, st.bikeCardLabels[idx],
                            st.bikeCardVals[idx], st.bikeCardNumeric[idx],
                            cardInk(st, st.bikeCardColors[idx], fg, light),
                            light, x + c * cw + cw / 2, t + r * rh, cw, rh);
                }
            }
        } else {
            for (var c = 0; c < 2; c += 1) {
                putCard(dc, lc, st.bikeCardLabels[c], st.bikeCardVals[c],
                        st.bikeCardNumeric[c],
                        cardInk(st, st.bikeCardColors[c], fg, light), light,
                        x + c * cw + cw / 2, t, cw, h);
            }
        }
    }

    // Bike M: alpha1 beside large cards in a wide slot (Edge 3/4-field rows),
    // or alpha1 above cards in a tall slot.
    function drawBikeM(dc as Graphics.Dc, lc as LayoutCache, st as FieldState,
                       fg as Number, light as Boolean) as Void {
        var t = lc.top;
        var h = lc.usableH;
        var l = lc.fullL;
        var uw = lc.fullR - lc.fullL;
        var twoCardRows = lc.bikeMTwoCardRows;
        if (lc.w >= h * 3 / 2) {
            var aw = uw * 42 / 100;
            putAlphaBox(dc, lc, st, light, l + aw / 2, t, aw, h);
            dc.setPenWidth(1);
            dc.setColor(divider(light), Graphics.COLOR_TRANSPARENT);
            dc.drawLine(l + aw, t + 4, l + aw, t + h - 4);
            putBikeMCards(dc, lc, st, fg, light, l + aw, uw - aw, t, h,
                          twoCardRows);
        } else {
            var th = h * 42 / 100;
            putAlphaBlock(dc, lc, st, light, lc.bikeMTopL, lc.bikeMTopR, t, th);
            dc.setPenWidth(1);
            dc.setColor(divider(light), Graphics.COLOR_TRANSPARENT);
            dc.drawLine(lc.bikeMBotL + 4, t + th, lc.bikeMBotR - 4, t + th);
            putBikeMCards(dc, lc, st, fg, light, lc.bikeMBotL,
                          lc.bikeMBotR - lc.bikeMBotL, t + th, h - th,
                          twoCardRows);
        }
    }

    // Wide M needs three columns (alpha1 46 %, HR and pace 27 % each), and a
    // value must fit 86 % of its column in the smallest font. A slot that is
    // wide on paper can be narrow where the bezel cuts it, so the visible
    // width decides, and the layout degrades to stacked and then to S.
    function drawM(dc as Graphics.Dc, lc as LayoutCache, st as FieldState,
                   fg as Number, light as Boolean) as Void {
        var t = lc.top;
        var h = lc.usableH;
        var colMin = lc.colMin;
        var l = lc.fullL;
        var uw = lc.fullR - lc.fullL;
        if (lc.w >= h * 3 / 2 && uw * 2322 >= colMin * 10000) {
            // Wide: alpha1 | HR | pace side by side.
            var aw = uw * 46 / 100;
            var cw = (uw - aw) / 2;
            putAlphaBox(dc, lc, st, light, l + aw / 2, t, aw, h);
            putValue(dc, lc, fg, light, l + aw + cw / 2, t, cw, h, st.hrText,
                     st.hrNumeric, st.sUnitBpm);
            putValue(dc, lc, fg, light, l + aw + cw + cw / 2, t, cw, h,
                     st.paceText, st.paceNumeric, st.paceUnit);
        } else if (uw * 43 >= colMin * 100) {
            // Tall: alpha1 on top, HR and pace side by side below.
            var th = h * 56 / 100;
            putAlphaBlock(dc, lc, st, light, lc.mTopL, lc.mTopR, t, th);
            var bw = (lc.mBotR - lc.mBotL) / 2;
            putValue(dc, lc, fg, light, lc.mBotL + bw / 2, t + th, bw, h - th,
                     st.hrText, st.hrNumeric, st.sUnitBpm);
            putValue(dc, lc, fg, light, lc.mBotL + bw + bw / 2, t + th, bw,
                     h - th, st.paceText, st.paceNumeric, st.paceUnit);
        } else {
            drawS(dc, lc, st, fg, light);
        }
    }

    // Two small texts evenly spaced across [l, r]; empty ones are skipped.
    function putRow2(dc as Graphics.Dc, lc as LayoutCache,
                     l as Number, r as Number, c0 as Number, c1 as Number,
                     t as Number, h as Number,
                     s0 as String, s1 as String) as Void {
        var w = r - l;
        var colW = w / 2 * 96 / 100;
        var cy = t + h / 2;
        if (s0.length() > 0) {
            dc.setColor(c0, Graphics.COLOR_TRANSPARENT);
            var f0 = SMALL_FONTS[fitIdx(dc, s0, SMALL_FONTS, lc.smallFontH,
                                        colW, h)];
            put(dc, l + w / 4, cy, f0, s0);
        }
        if (s1.length() > 0) {
            if (s0.length() == 0 || c1 != c0) {
                dc.setColor(c1, Graphics.COLOR_TRANSPARENT);
            }
            var f1 = SMALL_FONTS[fitIdx(dc, s1, SMALL_FONTS, lc.smallFontH,
                                        colW, h)];
            put(dc, l + w * 3 / 4, cy, f1, s1);
        }
    }

    // Three small texts evenly spaced across [l, r]; empty ones are skipped.
    function putRow3(dc as Graphics.Dc, lc as LayoutCache,
                     l as Number, r as Number, fg as Number,
                     t as Number, h as Number,
                     s0 as String, s1 as String, s2 as String) as Void {
        var w = r - l;
        var colW = w / 3 * 96 / 100;
        var cy = t + h / 2;
        dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
        if (s0.length() > 0) {
            var f0 = SMALL_FONTS[fitIdx(dc, s0, SMALL_FONTS, lc.smallFontH,
                                        colW, h)];
            put(dc, l + w / 6, cy, f0, s0);
        }
        if (s1.length() > 0) {
            var f1 = SMALL_FONTS[fitIdx(dc, s1, SMALL_FONTS, lc.smallFontH,
                                        colW, h)];
            put(dc, l + w * 3 / 6, cy, f1, s1);
        }
        if (s2.length() > 0) {
            var f2 = SMALL_FONTS[fitIdx(dc, s2, SMALL_FONTS, lc.smallFontH,
                                        colW, h)];
            put(dc, l + w * 5 / 6, cy, f2, s2);
        }
    }

    function drawSpark(dc as Graphics.Dc, lc as LayoutCache, st as FieldState,
                       light as Boolean, l as Number, r as Number,
                       t as Number, h as Number) as Void {
        var uw = r - l;
        var lbl = (uw >= 140 && h >= 3 * lc.xtinyH) ? lc.sparkLblW : 0;
        var pw = uw - lbl;
        if (h < 14 || pw <= 0) {
            return;
        }
        var plotH = h - ((h >= 36) ? 8 : 4);
        var plotB = t + h - ((h >= 36) ? 4 : 2);

        var yMin = 0.25f;
        if (st.vt2 - 0.12f < yMin) {
            yMin = st.vt2 - 0.12f;
        }
        if (yMin < 0.05f) {
            yMin = 0.05f;
        }
        var yMax = 1.25f;
        if (st.vt1 + 0.20f > yMax) {
            yMax = st.vt1 + 0.20f;
        }
        var n = st.sparkCount();
        var maxV = st.sparkMax();
        if (maxV > yMax - 0.08f) {
            yMax = (((maxV + 0.15f) * 4.0f).toNumber() + 1).toFloat() / 4.0f;
            if (yMax > 1.85f) {
                yMax = 1.85f;
            }
        }
        var span = yMax - yMin;

        dc.setPenWidth(1);
        // Reference lines at VT1 and VT2 (preformatted strings, no refs array).
        dc.setColor(grey(light), Graphics.COLOR_TRANSPARENT);
        var y = plotB - ((st.vt1 - yMin) / span * plotH).toNumber();
        dc.drawLine(l, y, l + pw, y);
        if (lbl > 0) {
            dc.drawText(l + pw + 3, y, Graphics.FONT_XTINY, st.vt1Text,
                        Graphics.TEXT_JUSTIFY_LEFT
                        | Graphics.TEXT_JUSTIFY_VCENTER);
        }
        y = plotB - ((st.vt2 - yMin) / span * plotH).toNumber();
        dc.drawLine(l, y, l + pw, y);
        if (lbl > 0) {
            dc.drawText(l + pw + 3, y, Graphics.FONT_XTINY, st.vt2Text,
                        Graphics.TEXT_JUSTIFY_LEFT
                        | Graphics.TEXT_JUSTIFY_VCENTER);
        }
        // The series, newest at the right edge; gaps stay gaps.
        dc.setPenWidth((uw >= 360) ? 3 : ((h >= 40) ? 2 : 1));
        var dx = pw.toFloat() / (Limits.SPARK_N - 1);
        var px = 0;
        var py = 0;
        var havePrev = false;
        var lastX = 0;
        var lastY = 0;
        var lastV = -1.0f;
        var lastColor = -1;
        var x = 0;
        var v = 0.0f;
        for (var i = 0; i < n; i += 1) {
            v = st.sparkAt(i);
            if (v < 0.0f) {
                havePrev = false;
            } else {
                lastV = v;
                if (v > yMax) {
                    v = yMax;
                } else if (v < yMin) {
                    v = yMin;
                }
                x = l + ((Limits.SPARK_N - n + i) * dx).toNumber();
                y = plotB - ((v - yMin) / span * plotH).toNumber();
                var col = colorFor(lastV, st, light);
                if (col != lastColor) {
                    dc.setColor(col, Graphics.COLOR_TRANSPARENT);
                    lastColor = col;
                }
                if (havePrev) {
                    dc.drawLine(px, py, x, y);
                } else {
                    dc.drawPoint(x, y);
                }
                px = x;
                py = y;
                havePrev = true;
                lastX = x;
                lastY = y;
            }
        }
        dc.setPenWidth(1);
        if (lastV >= 0.0f) {
            var endCol = colorFor(lastV, st, light);
            if (endCol != lastColor) {
                dc.setColor(endCol, Graphics.COLOR_TRANSPARENT);
            }
            dc.fillCircle(lastX, lastY, (uw >= 360) ? 4 : 3);
        }
    }

    function drawBikeLRound(dc as Graphics.Dc, lc as LayoutCache,
                            st as FieldState, fg as Number,
                            light as Boolean) as Void {
        var top = lc.top;
        var h = lc.usableH;
        var ah = h * 30 / 100;
        var half = (lc.bikeLRHeroR - lc.bikeLRHeroL) / 2;
        putAlphaBox(dc, lc, st, light, lc.bikeLRHeroL + half / 2, top, half,
                    ah);
        putValue(dc, lc, fg, light, lc.bikeLRHeroL + half + half / 2, top,
                 half, ah, st.wText, st.wNumeric, st.wCaption);
        var gh = h * 42 / 100;
        var rh = gh / 2;
        var y = top + ah;
        var cw0 = (lc.bikeLRRow0R - lc.bikeLRRow0L) / 2;
        for (var c = 0; c < 2; c += 1) {
            var idx0 = 1 + c;
            putCard(dc, lc, st.bikeCardLabels[idx0], st.bikeCardVals[idx0],
                    st.bikeCardNumeric[idx0],
                    cardInk(st, st.bikeCardColors[idx0], fg, light),
                    light, lc.bikeLRRow0L + c * cw0 + cw0 / 2, y, cw0, rh);
        }
        var cw1 = (lc.bikeLRRow1R - lc.bikeLRRow1L) / 2;
        for (var c = 0; c < 2; c += 1) {
            var idx1 = 3 + c;
            putCard(dc, lc, st.bikeCardLabels[idx1], st.bikeCardVals[idx1],
                    st.bikeCardNumeric[idx1],
                    cardInk(st, st.bikeCardColors[idx1], fg, light),
                    light, lc.bikeLRRow1L + c * cw1 + cw1 / 2, y + rh, cw1,
                    rh);
        }
        y += gh + 2;
        drawSpark(dc, lc, st, light, lc.bikeLRSparkL, lc.bikeLRSparkR, y,
                  lc.bottom - y);
    }

    function drawBikeL(dc as Graphics.Dc, lc as LayoutCache, st as FieldState,
                       fg as Number, light as Boolean) as Void {
        var rows = lc.bikeLRows;
        var cw = (lc.fullR - lc.fullL) / 2;
        var rh = ((rows == 3)
                  ? lc.usableH
                  : (lc.usableH * 78 / 100)) / rows;
        var y = lc.top + rows * rh;

        dc.setPenWidth(1);
        dc.setColor(divider(light), Graphics.COLOR_TRANSPARENT);
        dc.drawLine(lc.fullL + cw, lc.top + 4, lc.fullL + cw, y - 4);
        var r = 1;
        for (r = 1; r < rows; r += 1) {
            dc.drawLine(lc.fullL + 4, lc.top + r * rh, lc.fullR - 4,
                        lc.top + r * rh);
        }
        if (rows == 4) {
            dc.drawLine(lc.fullL + 4, y, lc.fullR - 4, y);
        }

        putAlphaCard(dc, lc, st, light, lc.fullL + cw / 2, lc.top, cw, rh);
        putCard(dc, lc, st.bikeCardLabels[0], st.bikeCardVals[0],
                st.bikeCardNumeric[0],
                cardInk(st, st.bikeCardColors[0], fg, light), light,
                lc.fullL + cw + cw / 2, lc.top, cw, rh);
        var c = 0;
        for (r = 1; r < rows; r += 1) {
            for (c = 0; c < 2; c += 1) {
                var idx = r * 2 + c - 1;
                putCard(dc, lc, st.bikeCardLabels[idx], st.bikeCardVals[idx],
                        st.bikeCardNumeric[idx],
                        cardInk(st, st.bikeCardColors[idx], fg, light),
                        light, lc.fullL + c * cw + cw / 2, lc.top + r * rh, cw,
                        rh);
            }
        }

        if (rows == 4) {
            drawSpark(dc, lc, st, light, lc.bikeLSparkL, lc.bikeLSparkR, y + 2,
                      lc.bottom - (y + 2));
        }
    }

    function drawL(dc as Graphics.Dc, lc as LayoutCache, st as FieldState,
                   fg as Number, light as Boolean) as Void {
        // Row heights follow the font, not the slot, so the rows never
        // overlap on high-resolution screens. Tall slots get two text rows
        // (HR | pace, then artifacts | battery), short ones a single row.
        var tr = lc.lTr;
        var tall = lc.lTall;
        var rows = tall ? 2 : 1;
        var ah = lc.lAh;
        var top = lc.top;
        if (st.valid) {
            // Value in the middle, zone marker to its right when it fits.
            var w = lc.lHeroR - lc.lHeroL;
            var cx = lc.lHeroL + w / 2;
            var used = putAlpha(dc, lc, st, light, cx, top + ah / 2,
                                w * 64 / 100, ah * 94 / 100);
            var zw = w / 2 - used / 2;
            if (zw > 20) {
                putZone(dc, lc, st, light, cx + used / 2 + zw / 2,
                        top + ah / 2, zw, ah / 2);
            }
        } else {
            putAlphaBlock(dc, lc, st, light, lc.lHeroL, lc.lHeroR, top, ah);
        }
        var y = top + ah;
        if (tall) {
            putRow2(dc, lc, lc.lRow0L, lc.lRow0R, fg, fg, y, tr,
                    st.hrBpmText, st.paceFullText);
            putRow2(dc, lc, lc.lRow1L, lc.lRow1R,
                    artifactInk(st, fg, light),
                    cardInk(st, st.row2RightColor, fg, light),
                    y + tr, tr,
                    st.artifactText, st.row2RightText);
        } else {
            putRow3(dc, lc, lc.lRow0L, lc.lRow0R, fg, y, tr,
                    st.hrText, st.paceText, st.artifactText);
        }
        y += rows * tr + 2;
        drawSpark(dc, lc, st, light, lc.lSparkL, lc.lSparkR, y, lc.bottom - y);
    }

    // bg: the slot background (WHITE or BLACK), obscurity: the OBSCURE_* bits.
    // Reuses a LayoutCache populated in onLayout(dc); recomputes automatically
    // if width, height, or obscurity changed.
    function drawWithCache(dc as Graphics.Dc, st as FieldState, bg as Number,
                           obscurity as Number, lc as LayoutCache) as Void {
        var light = (bg == Graphics.COLOR_WHITE);
        var fg = light ? Graphics.COLOR_BLACK : Graphics.COLOR_WHITE;
        dc.setColor(fg, bg);
        dc.clear();

        lc.ensure(dc, obscurity);
        var tier = lc.tier;
        if (tier == TIER_L) {
            if (st.bike) {
                if (lc.isRound) {
                    drawBikeLRound(dc, lc, st, fg, light);
                } else {
                    drawBikeL(dc, lc, st, fg, light);
                }
            } else {
                drawL(dc, lc, st, fg, light);
            }
        } else if (tier == TIER_M) {
            if (st.bike) {
                drawBikeM(dc, lc, st, fg, light);
            } else {
                drawM(dc, lc, st, fg, light);
            }
        } else {
            drawS(dc, lc, st, fg, light);
        }
    }

    // Backward-compatible uncached entry point (used by tests).
    function draw(dc as Graphics.Dc, st as FieldState, bg as Number,
                  obscurity as Number) as Void {
        var lc = new LayoutCache(dc, obscurity);
        drawWithCache(dc, st, bg, obscurity, lc);
    }
}
