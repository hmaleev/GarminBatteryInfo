import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

(:glance)
class BatteryInfoApp extends Application.AppBase {

    // Nullable because they are initialized in getInitialView(), not initialize().
    // (Initializing views in initialize() would crash the background process.)
    private var _pages     as Array?;
    private var _delegate  as PageDelegate?;
    private var _pageIndex as Number;

    // Total number of pages — update this when pages are added or removed.
    private const NUM_PAGES = 4;

    (:glance)
    function initialize() {
        AppBase.initialize();
        _pageIndex = 0;
    }

    function onStart(state as Dictionary?) as Void {
        // Temporal events are one-shot; subsequent re-registrations happen
        // inside BatteryInfoBackground.onTemporalEvent().
        Background.registerForTemporalEvent(new Time.Duration(5 * 60));
    }

    // SDK template pattern: views are created here, not in initialize().
    // Return type must be exactly [Views] or [Views, InputDelegates].
    function getInitialView() as [Views] or [Views, InputDelegates] {
        var model = new BatteryModel();
        _pages = [
            new OverviewView(model),    // Page 1: battery level + estimates
            new RatesView(model),       // Page 2: DSC/SOL/USB modes, 3/6/12/24h
            new HourlyChartView(model), // Page 3: hourly dot+line chart
            new DailyChartView(model)   // Page 4: daily bar chart
        ] as Array;
        _delegate = new PageDelegate(self);
        return [ _pages[0] as Views, _delegate ];
    }

    (:glance)
    function getGlanceView() {
        var model = new BatteryModel();
        return [new GlanceView(model)];
    }

    function getServiceDelegate() as Array {
        return [new BatteryInfoBackground()] as Array;
    }

    // Called by PageDelegate to navigate between pages.
    function switchPage(delta as Number) as Void {
        var pages    = _pages;
        var delegate = _delegate;
        if (pages == null || delegate == null) { return; }

        _pageIndex = (_pageIndex + delta + NUM_PAGES) % NUM_PAGES;
        var animation = (delta > 0) ? WatchUi.SLIDE_UP : WatchUi.SLIDE_DOWN;
        WatchUi.switchToView(pages[_pageIndex] as Views, delegate, animation);
    }

    // Called by PageDelegate to forward ENTER to the active view.
    function onEnterCurrentPage() as Void {
        var pages = _pages;
        if (pages == null) { return; }
        var view = pages[_pageIndex];
        if (view has :cycleWindow) {
            view.cycleWindow();
            WatchUi.requestUpdate();
        }
    }

}
