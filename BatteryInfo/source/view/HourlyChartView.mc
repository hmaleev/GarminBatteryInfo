import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//
// HourlyChartView — Page 3
// Dot-and-line chart of battery level over the last 3 h / 6 h / 12 h / 24 h.
// ENTER cycles the time window.
//
class HourlyChartView extends WatchUi.View {

    private const SCREEN_W = 176;
    private const MARGIN   = 16;
    // Chart boundaries — kept away from bezel corners and footer
    private const CHART_X  = 22;   // room for Y-axis labels on the left
    private const CHART_Y  = 26;   // below header row
    private const CHART_W  = 146;
    private const CHART_H  = 106;  // bottom at Y=132; footer starts at Y=144

    private var _model       as BatteryModel;
    private var _windowHours as Number;
    private var _windows     as Array;
    private var _windowIdx   as Number;

    function initialize(model as BatteryModel) {
        View.initialize();
        _model       = model;
        _windows     = [3, 6, 12, 24] as Array;
        _windowIdx   = 3;
        _windowHours = _windows[_windowIdx];
    }

    function onShow() as Void {}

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
            dc.drawText(SCREEN_W / 2, 88, Graphics.FONT_SMALL,
                "No data yet", Graphics.TEXT_JUSTIFY_CENTER);
        } else {
            _drawGrid(dc);
            _drawYAxisLabels(dc);
            _drawChart(dc, slice);
        }

        _drawFooter(dc, slice);
    }

    private function _drawHeader(dc as Graphics.Dc) as Void {
        // Y=12: far enough from the top-corner bezel cutoff
        dc.drawText(MARGIN, 12, Graphics.FONT_XTINY,
            "HOURLY", Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(SCREEN_W - MARGIN, 12, Graphics.FONT_XTINY,
            "[" + _windowHours.toString() + "h]", Graphics.TEXT_JUSTIFY_RIGHT);
    }

    private function _drawGrid(dc as Graphics.Dc) as Void {
        // Dashed horizontal lines at 25 %, 50 %, 75 %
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
    }

    private function _drawYAxisLabels(dc as Graphics.Dc) as Void {
        // Only label the three grid lines (25/50/75) — omitting 0 and 100
        // prevents overlap with the chart top edge, chart bottom edge, and footer.
        dc.drawText(CHART_X - 2, _batteryToY(75), Graphics.FONT_XTINY,
            "75", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(CHART_X - 2, _batteryToY(50), Graphics.FONT_XTINY,
            "50", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(CHART_X - 2, _batteryToY(25), Graphics.FONT_XTINY,
            "25", Graphics.TEXT_JUSTIFY_RIGHT);
    }

    private function _drawChart(dc as Graphics.Dc, slice as Array) as Void {
        var count = slice.size();
        var xStep = (count > 1) ? CHART_W.toFloat() / (count - 1) : 0.0f;

        var prevX = -1;
        var prevY = -1;

        for (var i = 0; i < count; i++) {
            var reading = slice[i];
            var px = (CHART_X + (i * xStep)).toNumber();
            var py = _batteryToY(reading["b"] as Number);

            if (prevX >= 0) {
                dc.drawLine(prevX, prevY, px, py);
            }
            dc.fillCircle(px, py, 3);

            prevX = px;
            prevY = py;
        }
    }

    private function _drawFooter(dc as Graphics.Dc, slice as Array) as Void {
        // Footer starts at Y=144 — safely below chart bottom (Y=132) and the
        // lowest Y-axis label which sits inside the chart area.
        var rate    = _model.calculateRate(slice);
        dc.drawText(MARGIN, 144, Graphics.FONT_XTINY,
            "Rate: " + BatteryModel.formatRate(rate),
            Graphics.TEXT_JUSTIFY_LEFT);

        var reading  = _model.getCurrentReading();
        var charging = (reading["c"] as Number) != CHARGE_DISCHARGING;
        var remHours = _model.estimateRemainingHours(reading["b"] as Number, rate);
        dc.drawText(MARGIN, 158, Graphics.FONT_XTINY,
            "Est: " + BatteryModel.formatRemaining(remHours, charging),
            Graphics.TEXT_JUSTIFY_LEFT);
    }

    private function _batteryToY(pct as Number) as Number {
        return CHART_Y + CHART_H - ((pct * CHART_H) / 100).toNumber();
    }

}
