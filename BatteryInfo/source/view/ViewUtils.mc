import Toybox.Graphics;
import Toybox.Lang;

//
// Shared drawing utilities used by all page views.
//
module ViewUtils {

    // Draws a 4-dot vertical page indicator at the left edge of the screen.
    // currentPage is 1-based (1 = OverviewView, 2 = HourlyChartView, 3 = DailyChartView, 4 = SolarChartView).
    function drawPageIndicator(dc as Graphics.Dc, currentPage as Number) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < Constants.NUM_PAGES; i++) {
            var r = (i == currentPage - 1) ? 3 : 1;
            dc.fillCircle(5, 67 + i * 14, r);
        }
    }

}
