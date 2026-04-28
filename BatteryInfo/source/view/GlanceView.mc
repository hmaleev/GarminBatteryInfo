import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

//
// GlanceView — shown when the user swipes to see app glances on the watch face.
//
// Layout within the ~176 x 76 px glance clip area:
//
//   Y= 4   "BATTERY"  (FONT_XTINY, left)          "USB"/"SOL" (FONT_XTINY, right)
//   Y=20   "78%"      (FONT_LARGE, left)           "14.2d"     (FONT_SMALL, right)
//   Y=52   [=========battery bar, 160px wide=======]
//   Y=64   "-0.3%/h"  (FONT_XTINY, left)  — omitted when charging or rate unknown
//
(:glance)
class GlanceView extends WatchUi.GlanceView {

    private const SCREEN_W = 176;
    private const MARGIN   = 8;
    private const BAR_W    = 160;
    private const BAR_H    = 10;

    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);

        // Call System directly — BatteryDao is (:background) only, so the
        // glance binary may not include it, and any access via _model that
        // routes through the DAO would throw at runtime.
        var level    = null;
        var charging = false;
        try {
            var stats = System.getSystemStats();
            if (stats != null && stats.battery != null) {
                level    = stats.battery.toNumber();
                charging = stats.charging;
            }
        } catch (e) {
            level = null;
        }

        var levelStr = (level != null) ? (level.toString() + "%") : "--%";
        var remStr   = charging ? "CHG" : "---";

        // Header (row 1) + values (row 2). Content area is roughly 45px tall,
        // so two FONT_XTINY rows (~15px each) at y=0 and y=18 fit cleanly.
        dc.drawText(MARGIN, 0, Graphics.FONT_XTINY,
            "BATTERY INFO", Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(MARGIN, 18, Graphics.FONT_XTINY,
            levelStr, Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(dc.getWidth() - MARGIN, 18, Graphics.FONT_XTINY,
            remStr, Graphics.TEXT_JUSTIFY_RIGHT);

    }

}
