import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//
// SolarChartView — Page 4
// Vertical bar chart of per-reading solar intensity (s field) over the
// last 3 h / 6 h / 12 h / 24 h. ENTER cycles the time window.
//
class SolarChartView extends WatchUi.View {

    private const MARGIN  = 16;
    private const CHART_Y = 75;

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

        if (slice.size() < 1) {
            dc.drawText(Constants.SCREEN_W / 2, 88, Graphics.FONT_SMALL,
                "No data yet", Graphics.TEXT_JUSTIFY_CENTER);
        } else {
            _drawGrid(dc);
            _drawYAxisLabels(dc);
            _drawChart(dc, slice);
        }

        _drawFooter(dc, slice);
        ViewUtils.drawPageIndicator(dc, 4);
    }

    private function _drawHeader(dc as Graphics.Dc) as Void {
        dc.drawText(MARGIN, 12, Graphics.FONT_XTINY,
            "SOLAR", Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(Constants.SUB_CX, Constants.SUB_CY - 8, Graphics.FONT_XTINY,
            "[" + _windowHours.toString() + "h]", Graphics.TEXT_JUSTIFY_CENTER);
    }

    private function _drawGrid(dc as Graphics.Dc) as Void {
        var gridX  = Constants.CHART_X + 10;
        var percents = [0, 25, 50, 75, 100] as Array;
        for (var i = 0; i < percents.size(); i++) {
            var y = _intensityToY(percents[i]);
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
        dc.drawText(Constants.CHART_X + 3, _intensityToY(100) - fontH, Graphics.FONT_XTINY,
            "100", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(Constants.CHART_X + 3, _intensityToY(50) - fontH, Graphics.FONT_XTINY,
            "50", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(Constants.CHART_X + 3, _intensityToY(0) - fontH, Graphics.FONT_XTINY,
            "0", Graphics.TEXT_JUSTIFY_RIGHT);
    }

    private function _drawChart(dc as Graphics.Dc, slice as Array) as Void {
        var count = slice.size();
        var chartStartX = Constants.CHART_X + 8;
        var chartW = Constants.CHART_W;
        var xStep = (count > 1) ? chartW.toFloat() / (count - 1) : 0.0f;
        var baseY = CHART_Y + Constants.CHART_H;

        // Bar width: at most 6px, never wider than the per-sample step.
        var barW = 6;
        if (count > 1) {
            var step = xStep.toNumber();
            if (step < barW) { barW = step; }
            if (barW < 1)    { barW = 1; }
        }

        for (var i = 0; i < count; i++) {
            var s = (slice[i] as Dictionary)["s"];
            if (s == null) { continue; }
            var intensity = (s as Numeric).toNumber();
            if (intensity <= 0) { continue; }
            var px = (chartStartX + (i * xStep)).toNumber();
            var py = _intensityToY(intensity);
            var h  = baseY - py;
            dc.fillRectangle(px - barW / 2, py, barW, h);
        }
    }

    private function _drawFooter(dc as Graphics.Dc, slice as Array) as Void {
        var avg = _averageIntensity(slice);
        var cx = Constants.SCREEN_W / 2;
        dc.drawText(cx, 132, Graphics.FONT_XTINY,
            "Avg: " + formatIntensity(avg),
            Graphics.TEXT_JUSTIFY_CENTER);

        var gains = _model.getHourlyChargeGains(_windowHours);
        var solStr = BatteryModel.formatPercent((gains["sol"] as Numeric).toFloat());
        if (!solStr.equals("---")) {
            dc.drawText(cx, 154, Graphics.FONT_XTINY,
                "S" + solStr, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    private function _averageIntensity(slice as Array) as Float or Null {
        var sum = 0;
        var n   = 0;
        for (var i = 0; i < slice.size(); i++) {
            var s = (slice[i] as Dictionary)["s"];
            if (s == null) { continue; }
            var v = (s as Numeric).toNumber();
            if (v <= 0) { continue; }
            sum += v;
            n   += 1;
        }
        if (n == 0) { return null; }
        return sum.toFloat() / n.toFloat();
    }

    private function _intensityToY(pct as Number) as Number {
        return CHART_Y + Constants.CHART_H - ((pct * Constants.CHART_H) / 100).toNumber();
    }

    static function formatIntensity(value as Float or Null) as String {
        if (value == null) { return "---"; }
        return value.format("%d") + "%";
    }

}
