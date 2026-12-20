import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Native Garmin DataFieldAlert banner (API Level 3.2.0+, like Garmin's built-in
// Performance Condition popup). Shown once when submaximal warm-up readiness
// locks, even if the athlete is viewing another data screen or using a Small /
// Medium data-field slot. Auto-dismisses per device firmware (~4-5 s).
class ReadinessAlert extends WatchUi.DataFieldAlert {
    private var _title as String;
    private var _valueText as String;
    private var _tierText as String;
    private var _detailText as String;
    private var _accent as Number;

    public function initialize(title as String, valueText as String,
                               tierText as String, detailText as String,
                               accent as Number) {
        DataFieldAlert.initialize();
        _title = title;
        _valueText = valueText;
        _tierText = tierText;
        _detailText = detailText;
        _accent = accent;
    }

    // Garmin NUMBER fonts drop non-digit glyphs like '/'; check strictly.
    private function isDigitsOnly(s as String) as Boolean {
        var chars = s.toCharArray();
        var n = chars.size();
        if (n == 0) {
            return false;
        }
        for (var i = 0; i < n; i += 1) {
            var ch = chars[i].toNumber();
            if (ch < 48 || ch > 57) {
                return false;
            }
        }
        return true;
    }

    // Trims text from the right if it still exceeds maxW in the smallest font.
    private function fitText(dc as Graphics.Dc, s as String,
                             font as Graphics.FontType,
                             maxW as Number) as String {
        if (maxW <= 0) { return ""; }
        if (dc.getTextWidthInPixels(s, font) <= maxW) {
            return s;
        }
        var n = s.length() - 1;
        while (n > 0) {
            var sub = s.substring(0, n);
            if (sub != null && dc.getTextWidthInPixels(sub, font) <= maxW) {
                return sub;
            }
            n -= 1;
        }
        return "";
    }

    // Usable horizontal width at vertical centre y for a line of height fh,
    // respecting circular bezel chord geometry on round watches.
    private function bandWidth(g as Layouts.Geom, y as Number,
                               fh as Number, capW as Number) as Number {
        var halfH = (fh + 1) / 2;
        g.band(y - halfH, y + halfH);
        var bw = g.r - g.l;
        return (bw > capW) ? capW : bw;
    }

    public function onUpdate(dc as Graphics.Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var g = new Layouts.Geom(w, h, 0);

        // High-contrast dark notification card with colored status bars
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        var barH = (h / 16 < 6) ? 6 : h / 16;
        dc.setColor(_accent, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, 0, w, barH);
        dc.fillRectangle(0, h - barH, w, barH);

        // Title (clamped to circular chord width at y = 14%)
        var titleY = (h * 14) / 100;
        var xtinyH = dc.getFontHeight(Graphics.FONT_XTINY);
        var maxTitleW = bandWidth(g, titleY, xtinyH, (w * 86) / 100);
        var title = fitText(dc, _title, Graphics.FONT_XTINY, maxTitleW);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, titleY, Graphics.FONT_XTINY, title,
                    Graphics.TEXT_JUSTIFY_CENTER
                        | Graphics.TEXT_JUSTIFY_VCENTER);

        // Hero readiness score (digits -> NUMBER font; "1/3" -> text font)
        var valY = (h * 45) / 100;
        var numFont = (isDigitsOnly(_valueText) && _valueText.length() <= 3)
            ? Graphics.FONT_NUMBER_HOT : Graphics.FONT_LARGE;
        var maxValW = bandWidth(g, valY, dc.getFontHeight(numFont),
                                (w * 78) / 100);
        if (dc.getTextWidthInPixels(_valueText, numFont) > maxValW) {
            numFont = Graphics.FONT_MEDIUM;
            maxValW = bandWidth(g, valY, dc.getFontHeight(numFont),
                                (w * 78) / 100);
            if (dc.getTextWidthInPixels(_valueText, numFont) > maxValW) {
                numFont = Graphics.FONT_SMALL;
            }
        }
        dc.setColor(_accent, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, valY, numFont, _valueText,
                    Graphics.TEXT_JUSTIFY_CENTER
                        | Graphics.TEXT_JUSTIFY_VCENTER);

        // Tier + actionable cue
        var tierY = (h * 72) / 100;
        var tierFont = Graphics.FONT_SMALL;
        var maxTierW = bandWidth(g, tierY, dc.getFontHeight(tierFont),
                                 (w * 82) / 100);
        if (dc.getTextWidthInPixels(_tierText, tierFont) > maxTierW) {
            tierFont = Graphics.FONT_XTINY;
            maxTierW = bandWidth(g, tierY, xtinyH, (w * 82) / 100);
        }
        var tier = fitText(dc, _tierText, tierFont, maxTierW);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, tierY, tierFont, tier,
                    Graphics.TEXT_JUSTIFY_CENTER
                        | Graphics.TEXT_JUSTIFY_VCENTER);

        // Anchor telemetry (clamped to circular chord width at y = 86%)
        var detY = (h * 86) / 100;
        var det = _detailText;
        var maxDetW = bandWidth(g, detY, xtinyH, (w * 80) / 100);
        if (dc.getTextWidthInPixels(det, Graphics.FONT_XTINY) > maxDetW) {
            var cut = det.find(" | ");
            if (cut != null && cut > 0) {
                var rest = det.substring(cut + 3, det.length());
                var cut2 = (rest != null) ? rest.find(" | ") : null;
                if (cut2 != null && cut2 > 0) {
                    var sub2 = det.substring(0, cut + 3 + cut2);
                    if (sub2 != null) {
                        det = sub2;
                    }
                }
                if (dc.getTextWidthInPixels(det, Graphics.FONT_XTINY) > maxDetW) {
                    var sub1 = det.substring(0, cut);
                    if (sub1 != null) {
                        det = sub1;
                    }
                }
            }
        }
        det = fitText(dc, det, Graphics.FONT_XTINY, maxDetW);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, detY, Graphics.FONT_XTINY, det,
                    Graphics.TEXT_JUSTIFY_CENTER
                        | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
