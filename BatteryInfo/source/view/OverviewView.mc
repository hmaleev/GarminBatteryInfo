import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

//
// OverviewView — Page 1
//
// The Instinct 3 Solar has a physical secondary circular display (62×62 px)
// that maps to canvas coordinates x=113..175, y=0..62 (center 144, 31).
//
// Two layouts depending on charge state:
//
//   CHARGING                    NOT CHARGING
//  ┌──────────────────────┐     ┌──────────────────────┐
//  │             ╭──────╮ │     │                       │
//  │             │ USB  │ │     │         49%           │
//  │             │  or  │ │     │                       │
//  │             │ SOL  │ │     │       [========]      │
//  │             ╰──────╯ │     │  ─────────────────    │
//  │         49%           │     │  Est: 14d             │
//  │       [========]      │     │  Garmin: 5.0d         │
//  │  ─────────────────    │     └──────────────────────┘
//  │  Est: CHG             │
//  │  Garmin: 5.0d         │
//  └──────────────────────┘
//
class OverviewView extends WatchUi.View {

    private const SCREEN_W = 176;
    private const MARGIN   = 16;
    private const BAR_W    = 144;
    private const BAR_H    = 12;

    // Secondary circular display on Instinct 3 Solar:
    // canvas region x=113..175, y=0..62 (center x=144, y=31, r≈31)
    private const SUB_CX = 144;
    private const SUB_CY = 31;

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

        var numFont;
        var numY;

        numY = 20;
        dc.drawText(30, numY, Graphics.FONT_SMALL,
                "BATTERY ", Graphics.TEXT_JUSTIFY_LEFT);


        if (charging) {
            // ── Secondary display: charging type label ───────────────────────
            // Drawn in the top-right circular subscreen region (center 144,31).
            var chargeLabel = (chargeType == CHARGE_USB) ? "USB" : "SOL";
            
            dc.drawText(SUB_CX, SUB_CY - 12, Graphics.FONT_SMALL,
                chargeLabel, Graphics.TEXT_JUSTIFY_CENTER);

            dc.drawText(SUB_CX, SUB_CY-8, Graphics.FONT_SMALL,
            level.toString() + "%", Graphics.TEXT_JUSTIFY_CENTER);


            // ── Main display: percentage starts below the subscreen region ───
            numFont = Graphics.FONT_TINY;
        } else {
            // ── Full screen: just the percentage, larger font ────────────────
            numFont = Graphics.FONT_TINY;

            // ── Battery percentage ───────────────────────────────────────────────
            dc.drawText(SUB_CX, SUB_CY-8, numFont,
            level.toString() + "%", Graphics.TEXT_JUSTIFY_CENTER);

        }


        // ── Battery bar ──────────────────────────────────────────────────────
        var barY = numY + dc.getFontHeight(numFont) + 32;
        var barX = (SCREEN_W - BAR_W) / 2;
        dc.drawRectangle(barX, barY, BAR_W, BAR_H);
        var fillW = ((level * (BAR_W - 2)) / 100).toNumber();
        if (fillW > 0) {
            dc.fillRectangle(barX + 1, barY + 1, fillW, BAR_H - 2);
        }

        // ── Divider ──────────────────────────────────────────────────────────
        var divY = barY + BAR_H + 8;

        // ── Estimates ────────────────────────────────────────────────────────
        _drawEstimates(dc, level, charging, divY);

        _drawPageIndicator(dc, 1);
    }

    private function _drawPageIndicator(dc as Graphics.Dc, currentPage as Number) as Void {
        var DOT_X   = 5;
        var DOT_Y0  = 67;
        var SPACING = 14;
        var PAGES   = 4;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        for (var i = 1; i <= PAGES; i++) {
            var y = DOT_Y0 + (i - 1) * SPACING;
            if (i == currentPage) {
                dc.fillCircle(DOT_X, y, 3);
            } else {
                dc.fillCircle(DOT_X, y, 1);
            }
        }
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

        // Solar intensity — only shown when actually charging via solar
        if ((_reading["c"] as Number) == CHARGE_SOLAR) {
            var solar = _reading["s"] as Number;
            dc.drawText(MARGIN, y, Graphics.FONT_XTINY,
                 "SOL: +" + solar.toString() + "%",
                Graphics.TEXT_JUSTIFY_LEFT);
            y += step;
        }

        // 7-day charge gains — only shown when at least one source has data
        var gains = _model.getChargeGains(7);
        var usbGain = gains["usb"] as Number;
        var solGain = gains["sol"] as Number;
        // var usbGain = 42; // MOCK
        // var solGain = 87; // MOCK
        if (solGain > 0) {
            dc.drawText(MARGIN, y, Graphics.FONT_XTINY,
                "7d SOL: +" + solGain.toString() + "%",
                Graphics.TEXT_JUSTIFY_LEFT);
            y += step;
        }
        if (usbGain > 0) {
            dc.drawText(MARGIN, y, Graphics.FONT_XTINY,
                "7d USB: +" + usbGain.toString() + "%",
                Graphics.TEXT_JUSTIFY_LEFT);
        }
    }

}
