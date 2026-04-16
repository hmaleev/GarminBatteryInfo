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

    private const SCREEN_W = 176;
    private const MARGIN   = 30;
    // Chart boundaries — kept away from bezel corners and footer
    private const CHART_X  = 35;   // room for Y-axis labels on the left
    private const CHART_Y  = 75;   // below header row
    private const CHART_W  = 125;
    private const CHART_H  = 75;   // compact chart; footer starts below

    private const SUB_CX = 144;
    private const SUB_CY = 31;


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

    function onShow() as Void {}

    function cycleWindow() as Void {
        _windowIdx   = (_windowIdx + 1) % _windows.size();
        _windowHours = _windows[_windowIdx];
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);

        // --- MOCK DATA: remove this block and uncomment the real call below ---
        var now = Time.now().value() as Number;
        var allMock = [
            { "t" => now - 86400, "b" => 100, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 82800, "b" => 92, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 79200, "b" => 92, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 75600, "b" => 92, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 72000, "b" => 91, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 68400, "b" => 91, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 64800, "b" => 91, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 61200, "b" => 89, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 57600, "b" => 88, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 54000, "b" => 88, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 50400, "b" => 88, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 46800, "b" => 87, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 43200, "b" => 87, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 39600, "b" => 87, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 36000, "b" => 86, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 32400, "b" => 86, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 28800, "b" => 85, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 25200, "b" => 84, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 21600, "b" => 84, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 18000, "b" => 84, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 14400, "b" => 83, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 10800, "b" => 83, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 7200,  "b" => 82, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now - 3600,  "b" => 82, "c" => CHARGE_DISCHARGING, "s" => 0 },
            { "t" => now,         "b" => 82, "c" => CHARGE_DISCHARGING, "s" => 0 },
        ] as Array;

        var cutoff = now - (_windowHours * 3600);
        var slice = [] as Array;
        for (var i = 0; i < allMock.size(); i++) {
            if ((allMock[i]["t"] as Number) > cutoff) {
                slice.add(allMock[i]);
            }

        }
        // --- END MOCK DATA ---
        // var slice = _model.getHourlySlice(_windowHours);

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
        _drawPageIndicator(dc, 3);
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

    private function _drawHeader(dc as Graphics.Dc) as Void {
        // Y=12: far enough from the top-corner bezel cutoff
        dc.drawText(MARGIN, 12, Graphics.FONT_XTINY,
            "LAST", Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(SUB_CX, SUB_CY-8, Graphics.FONT_XTINY,
            "[" + _windowHours.toString() + "h]", Graphics.TEXT_JUSTIFY_CENTER);
    }

    private function _drawGrid(dc as Graphics.Dc) as Void {
        // Dashed horizontal lines at 25 %, 50 %, 75 %
        // var labelW = dc.getTextWidthInPixels("75", Graphics.FONT_XTINY);
        var gridX  = CHART_X + 10;
        var percents = [0, 25, 50, 75, 100] as Array;
        for (var i = 0; i < percents.size(); i++) {
            var y = _batteryToY(percents[i]);
            var x = gridX;
            while (x <  SCREEN_W) {
                dc.drawPoint(x, y);
                dc.drawPoint(x + 1, y);
                x += 4;
            }
        }
    }

    private function _drawYAxisLabels(dc as Graphics.Dc) as Void {
        // Only label the three grid lines (25/50/75) — omitting 0 and 100
        // prevents overlap with the chart top edge, chart bottom edge, and footer.
        var fontH = dc.getFontHeight(Graphics.FONT_XTINY) / 2;
          dc.drawText(CHART_X+3, _batteryToY(100) - fontH, Graphics.FONT_XTINY,
            "100", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(CHART_X+3, _batteryToY(75) - fontH, Graphics.FONT_XTINY,
            "75", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(CHART_X+3, _batteryToY(50) - fontH, Graphics.FONT_XTINY,
            "50", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(CHART_X+3, _batteryToY(25) - fontH, Graphics.FONT_XTINY,
            "25", Graphics.TEXT_JUSTIFY_RIGHT);
        dc.drawText(CHART_X+3, _batteryToY(0) - fontH, Graphics.FONT_XTINY,
            "0", Graphics.TEXT_JUSTIFY_RIGHT);
    }

    private function _drawChart(dc as Graphics.Dc, slice as Array) as Void {
        var count = slice.size();
        var chartStartX = CHART_X + 8;
        var chartW = CHART_W ;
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
        // Footer starts at Y=144 — safely below chart bottom (Y=132) and the
        // lowest Y-axis label which sits inside the chart area.
        var rate    = _model.calculateRate(slice);
       

        var reading  = _model.getCurrentReading();
        var charging = (reading["c"] as Number) != CHARGE_DISCHARGING;
        var remHours = _model.estimateRemainingHours(reading["b"] as Number, rate);
         dc.drawText(MARGIN, 30, Graphics.FONT_XTINY,
            "Est: " + BatteryModel.formatRemaining(remHours, charging),
            Graphics.TEXT_JUSTIFY_LEFT);

         dc.drawText(MARGIN + 15, 152, Graphics.FONT_XTINY,
            "Rate: " + BatteryModel.formatRate(rate),
            Graphics.TEXT_JUSTIFY_LEFT);
    }

    private function _batteryToY(pct as Number) as Number {
        return CHART_Y + CHART_H - ((pct * CHART_H) / 100).toNumber();
    }

}
