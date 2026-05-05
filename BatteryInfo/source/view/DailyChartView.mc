import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

const DAY_NAMES = [ "S", "M", "T", "W", "T", "F", "S"] as Array;

//
// DailyChartView — Page 4
// Vertical bar chart of battery level for each day over the last 1 / 3 / 5 / 7 days.
// ENTER cycles the time window.
//
class DailyChartView extends WatchUi.View {

    private const MARGIN  = 30;
    private const CHART_Y = 70;
    private const LABEL_Y = 130;  // day-name row baseline


    private var _model      as BatteryModel;
    private var _windowDays as Number;
    private var _windows    as Array;
    private var _windowIdx  as Number;

    function initialize(model as BatteryModel) {
        View.initialize();
        _model      = model;
        _windows    = [ 3, 5, 7] as Array;
        _windowIdx  = 2;
        _windowDays = _windows[_windowIdx];
    }

    function onShow() as Void {
        _model.refresh();
    }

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
            dc.drawText(Constants.SCREEN_W / 2, 88, Graphics.FONT_SMALL,
                "No data yet", Graphics.TEXT_JUSTIFY_CENTER);
        } else {
            _drawGrid(dc);
            _drawYAxisLabels(dc);
            _drawBars(dc, slice);
        }

        _drawFooter(dc, slice);
        ViewUtils.drawPageIndicator(dc, 3);
    }

    private function _drawHeader(dc as Graphics.Dc) as Void {
        // Y=12: clear of top-corner bezel cutoff
        dc.drawText(MARGIN, 12, Graphics.FONT_XTINY,
            "DAILY", Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(Constants.SUB_CX, Constants.SUB_CY-8, Graphics.FONT_XTINY,
            "[" + _windowDays.toString() + "d]", Graphics.TEXT_JUSTIFY_CENTER);
    }

    private function _drawGrid(dc as Graphics.Dc) as Void {
        var gridX  = Constants.CHART_X + 10;
        var percents = [0, 25, 50, 75, 100] as Array;
        for (var i = 0; i < percents.size(); i++) {
            var y = _batteryToY(percents[i]);
            var x = gridX;
            while (x < Constants.SCREEN_W) {
                dc.drawPoint(x, y);
                dc.drawPoint(x + 1, y);
                x += 4;
            }
        }
    }

    private function _drawYAxisLabels(dc as Graphics.Dc) as Void {
        // Only label 0/50/100 — at the smaller chart height 25/75 labels overlap.
        var fontH = dc.getFontHeight(Graphics.FONT_XTINY) / 2;
        dc.drawText(Constants.CHART_X + 3, _batteryToY(100) - fontH, Graphics.FONT_XTINY,
            "100", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(Constants.CHART_X + 3, _batteryToY(50) - fontH, Graphics.FONT_XTINY,
            "50", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(Constants.CHART_X + 3, _batteryToY(0) - fontH, Graphics.FONT_XTINY,
            "0", Graphics.TEXT_JUSTIFY_RIGHT);
    }

    private function _drawBars(dc as Graphics.Dc, slice as Array) as Void {
        // Inset matches _drawGrid — leaves room for the Y-axis labels.
        var leftInset = 10;
        var barsAreaX = Constants.CHART_X + leftInset;
        var barsAreaW = Constants.CHART_W - leftInset;

        var slots = _windowDays;
        var gap   = 2;
        var barW  = (barsAreaW / slots) - gap;
        if (barW < 2) { barW = 2; }

        var totalUsed = (barW + gap) * slots;
        var offsetX   = (barsAreaW - totalUsed) / 2;
        if (offsetX < 0) { offsetX = 0; }
        var startX    = barsAreaX + offsetX;

        var now = Time.now().value() as Number;

        // All slots align to local-midnight calendar days ending with today:
        // rightmost = today, leftmost = (slots-1) days ago at 00:00.
        var info = Gregorian.info(new Time.Moment(now), Time.FORMAT_SHORT);
        var midnightToday = now - (info.hour * 3600 + info.min * 60 + info.sec);
        var leftEdge = midnightToday - ((slots - 1) * 86400);

        for (var slot = 0; slot < slots; slot++) {
            var barX      = startX + slot * (barW + gap);
            var slotStart = leftEdge + slot * 86400;
            var slotEnd   = slotStart + 86400;

            var found = false;
            for (var j = 0; j < slice.size(); j++) {
                var t = slice[j]["t"] as Number;
                if (t > slotStart && t <= slotEnd) {
                    var level = slice[j]["b"] as Number;
                    var barH  = (level * 60) / 100;
                    var barY  = CHART_Y + 60 - barH;
                    if (barH > 0) {
                        dc.fillRectangle(barX, barY, barW, barH);
                    }
                    _drawDayLabel(dc, t, barX + barW / 2);
                    found = true;
                    break;
                }
            }
            // Draw day label even if no data, based on the slot's date
            if (!found) {
                var slotMid = slotStart + 43200;
                _drawDayLabel(dc, slotMid, barX + barW / 2);
            }
        }
    }

    private function _drawDayLabel(dc as Graphics.Dc, timestamp as Number, centerX as Number) as Void {
        var moment = new Time.Moment(timestamp);
        var info   = Gregorian.info(moment, Time.FORMAT_SHORT);
        var dow    = info.day_of_week;
        var name   = (dow >= 1 && dow <= 7) ? DAY_NAMES[dow-1] : "?";
        dc.drawText(centerX, LABEL_Y, Graphics.FONT_XTINY, name,
            Graphics.TEXT_JUSTIFY_CENTER);
    }

    private function _drawFooter(dc as Graphics.Dc, slice as Array) as Void {
        var rate = _model.calculateRate(slice);
        dc.drawText(5, 34, Graphics.FONT_XTINY,
            "Avg " + BatteryModel.formatRatePerDay(rate),
            Graphics.TEXT_JUSTIFY_LEFT);

        var gains = _model.getChargeGains(_windowDays);
        var parts = BatteryModel.formatSourceGains(
            (gains["sol"] as Numeric).toFloat(),
            (gains["usb"] as Numeric).toFloat());
        if (parts.length() > 0) {
            dc.drawText(40, 152, Graphics.FONT_XTINY,
                parts, Graphics.TEXT_JUSTIFY_LEFT);
        }
    }

    private function _batteryToY(pct as Number) as Number {
        return CHART_Y + 60 - (pct * Constants.CHART_H / 100);
    }

}
 