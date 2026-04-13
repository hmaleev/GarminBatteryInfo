import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

const DAY_NAMES = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"] as Array;

//
// DailyChartView — Page 4
// Vertical bar chart of battery level for each day over the last 1 / 3 / 5 / 7 days.
// ENTER cycles the time window.
//
class DailyChartView extends WatchUi.View {

    private const SCREEN_W = 176;
    private const MARGIN   = 8;
    // Chart boundaries — leave room for header, day labels, and footer
    private const CHART_X  = 22;
    private const CHART_Y  = 26;
    private const CHART_W  = 146;
    private const CHART_H  = 96;   // bottom at Y=122; day labels at Y=126; footer at Y=144
    private const LABEL_Y  = 126;  // day-name row

    private var _model      as BatteryModel;
    private var _windowDays as Number;
    private var _windows    as Array;
    private var _windowIdx  as Number;

    function initialize(model as BatteryModel) {
        View.initialize();
        _model      = model;
        _windows    = [1, 3, 5, 7] as Array;
        _windowIdx  = 3;
        _windowDays = _windows[_windowIdx];
    }

    function onShow() as Void {}

    function cycleWindow() as Void {
        _windowIdx  = (_windowIdx + 1) % _windows.size();
        _windowDays = _windows[_windowIdx];
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);

        var slice = _model.getDailySlice(_windowDays);

        _drawHeader(dc);

        if (slice.size() == 0) {
            dc.drawText(SCREEN_W / 2, 88, Graphics.FONT_SMALL,
                "No data yet", Graphics.TEXT_JUSTIFY_CENTER);
        } else {
            _drawGrid(dc);
            _drawYAxisLabels(dc);
            _drawBars(dc, slice);
        }

        _drawFooter(dc, slice);
    }

    private function _drawHeader(dc as Graphics.Dc) as Void {
        // Y=12: clear of top-corner bezel cutoff
        dc.drawText(MARGIN, 12, Graphics.FONT_XTINY,
            "DAILY", Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(SCREEN_W - MARGIN, 12, Graphics.FONT_XTINY,
            "[" + _windowDays.toString() + "d]", Graphics.TEXT_JUSTIFY_RIGHT);
    }

    private function _drawGrid(dc as Graphics.Dc) as Void {
        var percents = [25, 50, 75] as Array;
        for (var i = 0; i < percents.size(); i++) {
            var y = _batteryToY(percents[i]);
            var x = CHART_X;
            while (x < CHART_X + CHART_W) {
                dc.drawPoint(x, y);
                dc.drawPoint(x + 1, y);
                x += 4;
            }
        }
        // Solid bottom axis line
        dc.drawLine(CHART_X, CHART_Y + CHART_H, CHART_X + CHART_W, CHART_Y + CHART_H);
    }

    private function _drawYAxisLabels(dc as Graphics.Dc) as Void {
        // Label the three grid lines only; omit 0 (overlaps bottom axis / day labels)
        // and 100 (too close to chart top edge).
        dc.drawText(CHART_X - 2, _batteryToY(75), Graphics.FONT_XTINY,
            "75", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(CHART_X - 2, _batteryToY(50), Graphics.FONT_XTINY,
            "50", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(CHART_X - 2, _batteryToY(25), Graphics.FONT_XTINY,
            "25", Graphics.TEXT_JUSTIFY_RIGHT);
    }

    private function _drawBars(dc as Graphics.Dc, slice as Array) as Void {
        var count = slice.size();
        var gap   = 2;
        var barW  = (CHART_W / count) - gap;
        if (barW < 2) { barW = 2; }

        var totalUsed = (barW + gap) * count;
        var offsetX   = (CHART_W - totalUsed) / 2;
        if (offsetX < 0) { offsetX = 0; }
        var startX    = CHART_X + offsetX;

        for (var i = 0; i < count; i++) {
            var reading = slice[i];
            var level   = reading["b"] as Number;
            var barH    = (level * CHART_H) / 100;
            var barX    = startX + i * (barW + gap);
            var barY    = CHART_Y + CHART_H - barH;

            if (barH > 0) {
                dc.fillRectangle(barX, barY, barW, barH);
            }
            dc.drawRectangle(barX, CHART_Y, barW, CHART_H);

            _drawDayLabel(dc, reading["t"] as Number, barX + barW / 2);
        }
    }

    private function _drawDayLabel(dc as Graphics.Dc, timestamp as Number, centerX as Number) as Void {
        var moment = new Time.Moment(timestamp);
        var info   = Gregorian.info(moment, Time.FORMAT_SHORT);
        var dow    = info.day_of_week;
        var name   = (dow >= 1 && dow <= 7) ? DAY_NAMES[dow - 1] : "?";
        dc.drawText(centerX, LABEL_Y, Graphics.FONT_XTINY, name,
            Graphics.TEXT_JUSTIFY_CENTER);
    }

    private function _drawFooter(dc as Graphics.Dc, slice as Array) as Void {
        // Y=144 is safely below day labels (LABEL_Y=126 + ~12px font = Y=138)
        var rate = _model.calculateRate(slice);
        dc.drawText(MARGIN, 144, Graphics.FONT_XTINY,
            "Avg: " + BatteryModel.formatRate(rate),
            Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(SCREEN_W - MARGIN, 144, Graphics.FONT_XTINY,
            "ENTER:cycle", Graphics.TEXT_JUSTIFY_RIGHT);
    }

    private function _batteryToY(pct as Number) as Number {
        return CHART_Y + CHART_H - (pct * CHART_H / 100);
    }

}
