import Toybox.Graphics;
import Toybox.Lang;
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

    private var _model as BatteryModel;

    function initialize(model as BatteryModel) {
        GlanceView.initialize();
        _model = model;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);

        var reading    = _model.getCurrentReading();
        var level      = reading["b"] as Number;
        var chargeType = reading["c"] as Number;
        var charging   = chargeType != CHARGE_DISCHARGING;

        // Row 1: header label + charge type
        dc.drawText(MARGIN, 0, Graphics.FONT_XTINY,
            "BATTERY INFO", Graphics.TEXT_JUSTIFY_LEFT);
    

        // Row 2: battery % (large, left) + estimate (right)
        dc.drawText(MARGIN, 26, Graphics.FONT_XTINY,
            level.toString() + "%", Graphics.TEXT_JUSTIFY_LEFT);
        var bestRate = _model.getBestRate();
        var remHours = _model.estimateRemainingHours(level, bestRate);
        var remStr   = formatRemainingDH(remHours, charging);
        dc.drawText(SCREEN_W - MARGIN-5, 26, Graphics.FONT_XTINY,
            remStr, Graphics.TEXT_JUSTIFY_RIGHT);

        
    }

    // Always-"Xd Yh" formatter. Charging → "CHG", unknown → "---".
    private function formatRemainingDH(hours as Float or Null, charging as Boolean) as String {
        if (charging) { return "CHG"; }
        if (hours == null) { return "---"; }
        var d = (hours / 24.0f).toNumber();
        var h = (hours - d * 24).toNumber();
        return Lang.format("$1$d $2$h", [d, h]);
    }

}
