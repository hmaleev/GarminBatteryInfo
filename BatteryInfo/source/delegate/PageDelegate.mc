import Toybox.Lang;
import Toybox.WatchUi;

//
// PageDelegate — shared input handler for all three pages.
//
// Navigation:
//   UP   → previous page (wraps)
//   DOWN → next page (wraps)
//   ENTER → forwards to the active view's cycleWindow() if it has one
//   BACK  → system handles app exit (return false = pass through)
//
class PageDelegate extends WatchUi.BehaviorDelegate {

    private var _app as BatteryInfoApp;

    function initialize(app as BatteryInfoApp) {
        BehaviorDelegate.initialize();
        _app = app;
    }

    function onNextPage() as Boolean {
        _app.switchPage(1);
        return true;
    }

    function onPreviousPage() as Boolean {
        _app.switchPage(-1);
        return true;
    }

    function onSelect() as Boolean {
        _app.onEnterCurrentPage();
        return true;
    }

    function onBack() as Boolean {
        return false;   // let the system handle exit
    }

}
