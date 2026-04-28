import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

//
// RatesView — Page 2
// Three cycled modes over 3 h / 6 h / 12 h / 24 h windows:
//   DSC — average discharge rate (%/h)
//   SOL — battery % charged by solar
//   USB — battery % charged via USB cable
// ENTER cycles the mode.
//
class RatesView extends WatchUi.View {

    private const MARGIN = 16;

    private const MODE_DSC = 0;
    private const MODE_SOL = 1;
    private const MODE_USB = 2;

    private var _model as BatteryModel;
    private var _mode  as Number;

    function initialize(model as BatteryModel) {
        View.initialize();
        _model = model;
        _mode  = MODE_DSC;
    }

    function onShow() as Void {
        _model.refresh();
    }

    function cycleWindow() as Void {
        _mode = (_mode + 1) % 3;
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);

        // ── Secondary display: mode label ────────────────────────────────────
        // Drawn in the top-right circular subscreen region (center 144, 31).
        var header;
        if (_mode == MODE_SOL) {
            header = "SOL";
        } else if (_mode == MODE_USB) {
            header = "USB";
        } else {
            header = "DSC";
        }
        dc.drawText(Constants.SUB_CX, Constants.SUB_CY - 8, Graphics.FONT_SMALL,
            header, Graphics.TEXT_JUSTIFY_CENTER);

        // ── Rows ─────────────────────────────────────────────────────────────
        // 4 windows (3/6/12/24 h), 22 px row step, FONT_SMALL.
        // Rows start below the subscreen area (y > 62) so right- aligned values
        // don't collide with the mode label.
        // Left edge: window label.  Right edge: value (right-aligned).
        var windows = [3, 6, 12, 24] as Array;
        var labels  = ["3h", "6h", "12h", "24h"] as Array;
        var yStart  = 72;
        var yStep   = 22;

        for (var i = 0; i < windows.size(); i++) {
            var hours = windows[i];
            var value;
            if (_mode == MODE_SOL) {
                value = BatteryModel.formatPercent(_model.getSourceGain(hours, CHARGE_SOLAR));
            } else if (_mode == MODE_USB) {
                value = BatteryModel.formatPercent(_model.getSourceGain(hours, CHARGE_USB));
            } else {
                value = BatteryModel.formatRate(_model.getAverageDischargeRate(hours));
            }
            var y = yStart + i * yStep;

            dc.drawText(MARGIN, y, Graphics.FONT_SMALL,
                labels[i], Graphics.TEXT_JUSTIFY_LEFT);
            dc.drawText(Constants.SCREEN_W - MARGIN, y, Graphics.FONT_SMALL,
                value, Graphics.TEXT_JUSTIFY_RIGHT);
        }

        ViewUtils.drawPageIndicator(dc, 2);
    }

}
