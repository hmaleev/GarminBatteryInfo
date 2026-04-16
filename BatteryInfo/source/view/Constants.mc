import Toybox.Lang;

//
// Shared layout constants for the Instinct 3 Solar 45mm display.
//
module Constants {

    // Main display width in pixels
    const SCREEN_W = 176;

    // Secondary circular display (62×62 px, canvas region x=113..175, y=0..62)
    const SUB_CX = 144;
    const SUB_CY = 31;

    // Shared chart layout (HourlyChartView and DailyChartView)
    const CHART_X = 35;
    const CHART_W = 125;
    const CHART_H = 75;

}
