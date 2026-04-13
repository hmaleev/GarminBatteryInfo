import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//
// RatesView — Page 2
// Discharge/charge rate for 1 h, 3 h, 6 h, 12 h, and 24 h windows.
//
class RatesView extends WatchUi.View {

    private const SCREEN_W = 176;
    private const MARGIN   = 16;

    private var _model as BatteryModel;

    function initialize(model as BatteryModel) {
        View.initialize();
        _model = model;
    }

    function onShow() as Void {}

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);

        // ── Header ────────────────────────────────────────────────────────────
        // Centered at Y=12 avoids top-corner bezel cutoff on both sides.
        dc.drawText(SCREEN_W / 2, 12, Graphics.FONT_XTINY,
            "RATES", Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawLine(MARGIN, 26, SCREEN_W - MARGIN, 26);

        // ── Rate rows ────────────────────────────────────────────────────────
        // 5 windows, 28 px row step, FONT_SMALL.
        // Left edge: window label.  Right edge: rate value (right-aligned).
        var windows = [1, 3, 6, 12, 24] as Array;
        var labels  = ["1h", "3h", "6h", "12h", "24h"] as Array;
        var yStart  = 34;
        var yStep   = 28;

        for (var i = 0; i < windows.size(); i++) {
            var slice = _model.getHourlySlice(windows[i]);
            var rate  = _model.calculateRate(slice);
            var y     = yStart + i * yStep;

            dc.drawText(MARGIN, y, Graphics.FONT_SMALL,
                labels[i], Graphics.TEXT_JUSTIFY_LEFT);
            dc.drawText(SCREEN_W - MARGIN, y, Graphics.FONT_SMALL,
                BatteryModel.formatRate(rate), Graphics.TEXT_JUSTIFY_RIGHT);
        }
    }

}
