import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

//
// OverviewView — Page 1
//
// The Instinct 3 Solar has a physical secondary circular display (62×62 px)
// at canvas coordinates x=113..175, y=0..62 (center 144, 31).
//
// Layout: "BATTERY" header, percentage (in subscreen when charging, otherwise
// centered there too), battery bar, then a single row with "Est:" (left) and
// "Today:" (right).
//
class OverviewView extends WatchUi.View {

    private const MARGIN = 16;
    private const BAR_W  = 144;
    private const BAR_H  = 12;

    private var _model   as BatteryModel;
    private var _reading as Dictionary;
    private var _stats   as System.Stats;

    function initialize(model as BatteryModel) {
        View.initialize();
        _model   = model;
        _reading = _model.getCurrentReading();
        _stats   = _model.getSystemStats();
    }

    function onShow() as Void {
        _model.refresh();
        _reading = _model.getCurrentReading();
        _stats   = _model.getSystemStats();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);

        var level      = _reading["b"] as Number;
        var chargeType = _reading["c"] as Number;
        var charging   = chargeType != CHARGE_DISCHARGING;

        var numFont = Graphics.FONT_TINY;
        var numY    = 20;

        dc.drawText(20, numY, Graphics.FONT_SMALL,
                "BATTERY", Graphics.TEXT_JUSTIFY_LEFT);

        if (charging) {
            // Secondary display (top-right circular subscreen, center 144,31):
            // charge-source label above, percentage below.
            var chargeLabel = (chargeType == CHARGE_USB) ? "USB" : "SOL";
            dc.drawText(Constants.SUB_CX, Constants.SUB_CY - 12, Graphics.FONT_SMALL,
                chargeLabel, Graphics.TEXT_JUSTIFY_CENTER);
            dc.drawText(Constants.SUB_CX, Constants.SUB_CY - 8, Graphics.FONT_SMALL,
                level.toString() + "%", Graphics.TEXT_JUSTIFY_CENTER);
        } else {
            dc.drawText(Constants.SUB_CX, Constants.SUB_CY - 8, numFont,
                level.toString() + "%", Graphics.TEXT_JUSTIFY_CENTER);
        }


        // ── Battery bar ──────────────────────────────────────────────────────
        var barY = numY + dc.getFontHeight(numFont) + 32;
        var barX = (Constants.SCREEN_W - BAR_W) / 2;
        dc.drawRectangle(barX, barY, BAR_W, BAR_H);
        var fillW = ((level * (BAR_W - 2)) / 100).toNumber();
        if (fillW > 0) {
            dc.fillRectangle(barX + 1, barY + 1, fillW, BAR_H - 2);
        }

        // ── Divider ──────────────────────────────────────────────────────────
        var divY = barY + BAR_H + 8;

        // ── Estimates ────────────────────────────────────────────────────────
        _drawEstimates(dc, level, charging, divY);

        ViewUtils.drawPageIndicator(dc, 1);
    }

    private function _drawEstimates(dc as Graphics.Dc, level as Number,
                                    charging as Boolean, startY as Number) as Void {
        // Prefer Garmin's own batteryInDays estimate when available; fall back
        // to our discharge-rate-based estimate otherwise.
        var estStr;
        var days = _stats.batteryInDays;
        if (!charging && days != null) {
            estStr = BatteryModel.formatDaysRemaining(days, false);
        } else {
            var bestRate = _model.getBestRate();
            var remHours = _model.estimateRemainingHours(level, bestRate);
            estStr = BatteryModel.formatRemaining(remHours, charging);
        }
        var dayDsc = _model.getDailyDischargePercent();
        dc.drawText(MARGIN, startY, Graphics.FONT_XTINY,
            "Est: " + estStr,
            Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(Constants.SCREEN_W, startY, Graphics.FONT_XTINY,
            "Today: " + BatteryModel.formatDischargePercent(dayDsc),
            Graphics.TEXT_JUSTIFY_RIGHT);

        // 7-day source-gain summary. Skipped when both sources round to "---".
        var gains = _model.getChargeGains(7);
        var parts = BatteryModel.formatSourceGains(
            (gains["sol"] as Numeric).toFloat(),
            (gains["usb"] as Numeric).toFloat());
        if (parts.length() > 0) {
            var rowY = startY + dc.getFontHeight(Graphics.FONT_XTINY) + 2;
            dc.drawText(Constants.SCREEN_W / 2, rowY, Graphics.FONT_XTINY,
                "7d: " + parts, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

}
