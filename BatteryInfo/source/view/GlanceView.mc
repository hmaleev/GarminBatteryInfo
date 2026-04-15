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
        dc.drawText(MARGIN, 4, Graphics.FONT_XTINY,
            "BATTERY", Graphics.TEXT_JUSTIFY_LEFT);
        if (charging) {
            var chargeLabel = (chargeType == CHARGE_USB) ? "USB" : "SOL";
            dc.drawText(SCREEN_W - MARGIN, 4, Graphics.FONT_XTINY,
                chargeLabel, Graphics.TEXT_JUSTIFY_RIGHT);
        }

        // Row 2: battery % (large, left) + estimate (right)
        dc.drawText(MARGIN, 20, Graphics.FONT_LARGE,
            level.toString() + "%", Graphics.TEXT_JUSTIFY_LEFT);
        var bestRate = _model.getBestRate();
        var remHours = _model.estimateRemainingHours(level, bestRate);
        var remStr   = BatteryModel.formatRemaining(remHours, charging);
        dc.drawText(SCREEN_W - MARGIN, 26, Graphics.FONT_SMALL,
            remStr, Graphics.TEXT_JUSTIFY_RIGHT);

        // Row 3: battery bar
        var barX = (SCREEN_W - BAR_W) / 2;
        dc.drawRectangle(barX, 52, BAR_W, BAR_H);
        var fillW = ((level * (BAR_W - 2)) / 100).toNumber();
        if (fillW > 0) {
            dc.fillRectangle(barX + 1, 53, fillW, BAR_H - 2);
        }

        // Row 4: discharge rate (omitted when charging or rate unknown)
        if (!charging && bestRate != null) {
            dc.drawText(MARGIN, 64, Graphics.FONT_XTINY,
                BatteryModel.formatRate(bestRate), Graphics.TEXT_JUSTIFY_LEFT);
        }
    }

}
