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
    private const LABEL_Y = 126;  // day-name row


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

    function onShow() as Void {}

    function cycleWindow() as Void {
        _windowIdx  = (_windowIdx + 1) % _windows.size();
        _windowDays = _windows[_windowIdx];
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);

        // --- MOCK DATA: remove this block and uncomment the real call below ---
        var now = Time.now().value() as Number;
        var allMock = [
            { "t" => now - 604800, "b" => 95, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 518400, "b" => 82, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 432000, "b" => 68, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 345600, "b" => 55, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 259200, "b" => 40, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 172800, "b" => 72, "c" => CHARGE_USB,         "s" => 0 },
            { "t" => now - 86400,  "b" => 60, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now,          "b" => 82, "c" => CHARGE_DISCHARGING, "s" => 0 }
        ] as Array;
        var cutoff = now - (_windowDays * 86400);
        var slice = [] as Array;
        for (var i = 0; i < allMock.size(); i++) {
            if ((allMock[i]["t"] as Number) > cutoff) {
                slice.add(allMock[i]);
            }
        }
        // --- END MOCK DATA ---
       // var slice = _model.getDailySlice(_windowDays);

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
        ViewUtils.drawPageIndicator(dc, 4);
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
        var fontH = dc.getFontHeight(Graphics.FONT_XTINY) / 2;
        dc.drawText(Constants.CHART_X + 3, _batteryToY(100) - fontH, Graphics.FONT_XTINY,
            "100", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(Constants.CHART_X + 3, _batteryToY(75) - fontH, Graphics.FONT_XTINY,
            "75", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(Constants.CHART_X + 3, _batteryToY(50) - fontH, Graphics.FONT_XTINY,
            "50", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(Constants.CHART_X + 3, _batteryToY(25) - fontH, Graphics.FONT_XTINY,
            "25", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(Constants.CHART_X + 3, _batteryToY(0) - fontH, Graphics.FONT_XTINY,
            "0", Graphics.TEXT_JUSTIFY_RIGHT);
    }

    private function _drawBars(dc as Graphics.Dc, slice as Array) as Void {
        var slots = _windowDays;
        var gap   = 2;
        var barW  = (Constants.CHART_W / slots) - gap;
        if (barW < 2) { barW = 2; }

        var totalUsed = (barW + gap) * slots;
        var offsetX   = (Constants.CHART_W - totalUsed) / 2;
        if (offsetX < 0) { offsetX = 0; }
        var startX    = Constants.CHART_X + offsetX;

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
                    var barH  = (level * Constants.CHART_H) / 100;
                    var barY  = CHART_Y + Constants.CHART_H - barH;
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
        dc.drawText(centerX, LABEL_Y + 20, Graphics.FONT_XTINY, name,
            Graphics.TEXT_JUSTIFY_CENTER);
    }

    private function _drawFooter(dc as Graphics.Dc, slice as Array) as Void {
        var rate = _model.calculateRate(slice);
        dc.drawText(MARGIN-12, 34, Graphics.FONT_XTINY,
            "Avg: " + BatteryModel.formatRate(rate),
            Graphics.TEXT_JUSTIFY_LEFT);
       
    }

    private function _batteryToY(pct as Number) as Number {
        return CHART_Y + Constants.CHART_H - (pct * Constants.CHART_H / 100);
    }

}
