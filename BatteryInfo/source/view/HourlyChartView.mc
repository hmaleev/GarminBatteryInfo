import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

//
// HourlyChartView — Page 3
// Dot-and-line chart of battery level over the last 3 h / 6 h / 12 h / 24 h.
// ENTER cycles the time window.
//
class HourlyChartView extends WatchUi.View {

    private const MARGIN  = 16;
    private const CHART_Y = 75;   // below header row


    private var _model       as BatteryModel;
    private var _windowHours as Number;
    private var _windows     as Array;
    private var _windowIdx   as Number;

    function initialize(model as BatteryModel) {
        View.initialize();
        _model       = model;
        _windows     = [3, 6, 12, 24] as Array; 
        _windowIdx   = 1;
        _windowHours = _windows[_windowIdx];
    }

    function onShow() as Void {
        _model.refresh();
    }

    function cycleWindow() as Void {
        _windowIdx   = (_windowIdx + 1) % _windows.size();
        _windowHours = _windows[_windowIdx];
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);

        var slice = _model.getHourlySlice(_windowHours);

        _drawHeader(dc);

        if (slice.size() < 2) {
            dc.drawText(Constants.SCREEN_W / 2, 88, Graphics.FONT_SMALL,
                "No data yet", Graphics.TEXT_JUSTIFY_CENTER);
        } else {
            _drawGrid(dc);
            _drawYAxisLabels(dc);
            _drawChart(dc, slice);
        }

        _drawFooter(dc, slice);
        ViewUtils.drawPageIndicator(dc, 2);
    }

    private function _drawHeader(dc as Graphics.Dc) as Void {
        // Y=12: far enough from the top-corner bezel cutoff
        dc.drawText(MARGIN, 12, Graphics.FONT_XTINY,
            "LAST", Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(Constants.SUB_CX, Constants.SUB_CY-8, Graphics.FONT_XTINY,
            "[" + _windowHours.toString() + "h]", Graphics.TEXT_JUSTIFY_CENTER);
    }

    private function _drawGrid(dc as Graphics.Dc) as Void {
        var gridX  = Constants.CHART_X + 10;
        var percents = [0, 25, 50, 75, 100] as Array;
        for (var i = 0; i < percents.size(); i++) {
            var y = _batteryToY(percents[i]);
            var x = gridX;
            while (x <  Constants.SCREEN_W) {
                dc.drawPoint(x, y);
                dc.drawPoint(x + 1, y);
                x += 4;
            }
        }
    }

    private function _drawYAxisLabels(dc as Graphics.Dc) as Void {
        // Only label 0/50/100 — at the smaller chart height the 25/75 labels
        // collide vertically with their neighbours.
        var fontH = dc.getFontHeight(Graphics.FONT_XTINY) / 2;
        dc.drawText(Constants.CHART_X+3, _batteryToY(100) - fontH, Graphics.FONT_XTINY,
            "100", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(Constants.CHART_X+3, _batteryToY(50) - fontH, Graphics.FONT_XTINY,
            "50", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(Constants.CHART_X+3, _batteryToY(0) - fontH, Graphics.FONT_XTINY,
            "0", Graphics.TEXT_JUSTIFY_RIGHT);
    }

    private function _drawChart(dc as Graphics.Dc, slice as Array) as Void {
        var count = slice.size();
        var chartStartX = Constants.CHART_X + 8;
        var chartW = Constants.CHART_W ;
        var xStep = (count > 1) ? chartW.toFloat() / (count - 1) : 0.0f;

        var prevX = -1; 
        var prevY = -1;

        for (var i = 0; i < count; i++) {
            var reading = slice[i];
            var px = (chartStartX + (i * xStep)).toNumber();
            var py = _batteryToY(reading["b"] as Number);

            if (prevX >= 0) {
                dc.drawLine(prevX, prevY, px, py);
            }
            dc.fillCircle(px, py , 3);

            prevX = px;
            prevY = py;
        }
    }
 
    private function _drawFooter(dc as Graphics.Dc, slice as Array) as Void {
        var rate     = _model.calculateRate(slice);
        var reading  = _model.getCurrentReading();
        var charging = (reading["c"] as Number) != CHARGE_DISCHARGING;
        var remHours = _model.estimateRemainingHours(reading["b"] as Number, rate);

        dc.drawText(MARGIN, 30, Graphics.FONT_XTINY,
            "Est: " + BatteryModel.formatRemaining(remHours, charging),
            Graphics.TEXT_JUSTIFY_LEFT);

        // Two stacked rows below the chart, centered so neither hits the
        // round display's bottom-corner curvature.
        var cx = Constants.SCREEN_W / 2;
        dc.drawText(cx, 132, Graphics.FONT_XTINY,
            "Avg: " + BatteryModel.formatRate(rate),
            Graphics.TEXT_JUSTIFY_CENTER);

        var gains = _model.getHourlyChargeGains(_windowHours);
        var parts = BatteryModel.formatSourceGains(
            (gains["sol"] as Numeric).toFloat(),
            (gains["usb"] as Numeric).toFloat());
        if (parts.length() > 0) {
            dc.drawText(cx, 154, Graphics.FONT_XTINY,
                parts, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    private function _batteryToY(pct as Number) as Number {
        return CHART_Y + Constants.CHART_H - ((pct * Constants.CHART_H) / 100).toNumber();
    }

}
