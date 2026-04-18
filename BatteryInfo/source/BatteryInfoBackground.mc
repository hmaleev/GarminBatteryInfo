import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

// Interval thresholds in seconds.
const BG_HOURLY_INTERVAL = 3600;
const BG_DAILY_INTERVAL  = 86400;

//
// BatteryInfoBackground — wakes via a temporal event registered in
// BatteryInfoApp.onStart(). Routes all Storage I/O through BatteryDao.
// Must NOT reference WatchUi or Graphics.
//
(:background)
class BatteryInfoBackground extends System.ServiceDelegate {

    private var _dao as BatteryDao;

    function initialize() {
        ServiceDelegate.initialize();
        _dao = new BatteryDao();
    }

    function onTemporalEvent() as Void {
        // Temporal events are one-shot — re-register for the next wake.
        Background.registerForTemporalEvent(new Time.Duration(5 * 60));

        var now  = _dao.now();
        var meta = _dao.getMeta();

        var lastHr = meta["lastHr"] as Number;
        var lastDy = meta["lastDy"] as Number;

        var reading    = _dao.getCurrentReading();
        var level      = reading["b"] as Number;
        var chargeType = reading["c"] as Number;

        // Accumulate charge gains since the last wake.
        // Only count positive battery deltas (actual charging, not noise).
        // Two independent tracks: hourly (accHrUsb/accHrSol, flushed each hour
        // into the hourly reading) and daily (accUsb/accSol, flushed each day).
        var lastB = _dao.getLastBattery();
        if (lastB != null) {
            var delta = level - lastB;
            if (delta > 0 && chargeType != CHARGE_DISCHARGING) {
                _dao.setDailyAccumulator(chargeType,
                    _dao.getDailyAccumulator(chargeType) + delta);
                _dao.setHourlyAccumulator(chargeType,
                    _dao.getHourlyAccumulator(chargeType) + delta);
            }
        }
        _dao.setLastBattery(level);

        if (now - lastHr >= BG_HOURLY_INTERVAL) {
            // Flush accumulated hourly charge gains into the reading, then reset.
            reading["gu"] = _dao.getHourlyAccumulator(CHARGE_USB);
            reading["gs"] = _dao.getHourlyAccumulator(CHARGE_SOLAR);
            _dao.setHourlyAccumulator(CHARGE_USB, 0);
            _dao.setHourlyAccumulator(CHARGE_SOLAR, 0);

            _dao.appendHourlyReading(reading);
            meta["lastHr"] = now;
        }

        if (now - lastDy >= BG_DAILY_INTERVAL) {
            // Flush accumulated daily charge gains into the reading, then reset.
            reading["gu"] = _dao.getDailyAccumulator(CHARGE_USB);
            reading["gs"] = _dao.getDailyAccumulator(CHARGE_SOLAR);
            _dao.setDailyAccumulator(CHARGE_USB, 0);
            _dao.setDailyAccumulator(CHARGE_SOLAR, 0);

            _dao.appendDailyReading(reading);
            meta["lastDy"] = now;
        }

        _dao.setMeta(meta);
    }

}
