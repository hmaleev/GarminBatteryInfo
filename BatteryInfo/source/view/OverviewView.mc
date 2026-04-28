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
// centered there too), battery bar, then estimate rows: "Est:", "Today:",
// optional "7d SOL:" / "7d USB:" rows when those sources have data.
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

        dc.drawText(30, numY, Graphics.FONT_SMALL,
                "BATTERY ", Graphics.TEXT_JUSTIFY_LEFT);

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
        var y    = startY;
        var step = 22;

        var bestRate = _model.getBestRate();
        var remHours = _model.estimateRemainingHours(level, bestRate);
        dc.drawText(MARGIN, y, Graphics.FONT_XTINY,
            "Est: " + BatteryModel.formatRemaining(remHours, charging),
            Graphics.TEXT_JUSTIFY_LEFT);
        y += step;

        var dayDsc = _model.getDailyDischargePercent();
        dc.drawText(MARGIN, y, Graphics.FONT_XTINY,
            "Today: " + BatteryModel.formatDischargePercent(dayDsc),
            Graphics.TEXT_JUSTIFY_LEFT);
        y += step;

        // 7-day charge gains — only shown when at least one source has data
        var gains   = _model.getChargeGains(7);
        var usbGain = (gains["usb"] as Numeric).toFloat();
        var solGain = (gains["sol"] as Numeric).toFloat();
        if (solGain >= 0.5f) {
            dc.drawText(MARGIN, y, Graphics.FONT_XTINY,
                "7d SOL: " + BatteryModel.formatPercent(solGain),
                Graphics.TEXT_JUSTIFY_LEFT);
            y += step;
        }
        if (usbGain >= 0.5f) {
            dc.drawText(MARGIN, y, Graphics.FONT_XTINY,
                "7d USB: " + BatteryModel.formatPercent(usbGain),
                Graphics.TEXT_JUSTIFY_LEFT);
        }
    }

}
