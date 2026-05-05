import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

// Interval thresholds in seconds.
const BG_HOURLY_INTERVAL = 3600;
const BG_DAILY_INTERVAL  = 86400;

// Minimum positive battery delta (% points, raw float) that counts as charging.
// Garmin reports stats.battery in ~0.1% steps; anything below this is noise.
const BG_MIN_DELTA = 0.05f;

// How long after the last non-discharging sample we still trust `lastC` as
// the source for a positive delta when the current sample reads DISCHARGING.
// Solar flickers wake-to-wake; an hour of silence means the panel is genuinely
// off and any tiny rise is measurement noise, not solar trickle.
const BG_LASTC_STALE_SEC = 3600;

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
        var chargeType = reading["c"] as Number;

        // Accumulate charge gains since the last wake using the RAW float
        // battery level. Sampling stats.battery.toNumber() loses sub-percent
        // trickle (solar can take many minutes to cross a whole-percent
        // boundary), so we track Floats internally. The reading's "b" field
        // is still the integer percent — that drives the user-visible display.
        var levelF = _dao.getRawBattery();
        var lastB  = _dao.getLastBattery();
        if (lastB != null) {
            var delta = levelF - lastB;
            if (delta >= BG_MIN_DELTA) {
                // Solar intensity flickers — at the moment of a wake we may
                // sample chargeType=DISCHARGING even though battery just rose.
                // Fall back to the most recent non-discharging source, but
                // only if it isn't stale — otherwise long-idle measurement
                // noise gets misattributed to a charge that ended hours ago.
                var attrType = chargeType;
                if (attrType == CHARGE_DISCHARGING) {
                    var lastCT = _dao.getLastChargeTime();
                    if (lastCT != 0 && (now - lastCT) <= BG_LASTC_STALE_SEC) {
                        attrType = _dao.getLastChargeType();
                    }
                }
                if (attrType != CHARGE_DISCHARGING) {
                    _dao.setDailyAccumulator(attrType,
                        _dao.getDailyAccumulator(attrType) + delta);
                    _dao.setHourlyAccumulator(attrType,
                        _dao.getHourlyAccumulator(attrType) + delta);
                }
            }
        }
        _dao.setLastBattery(levelF);
        if (chargeType != CHARGE_DISCHARGING) {
            _dao.setLastChargeType(chargeType);
            _dao.setLastChargeTime(now);
        }

        // A full USB top-up supersedes any prior solar contribution — the
        // panel's gains have effectively been replaced by wall power. Zero
        // both live accumulators and the stored per-reading "gs" fields so
        // displayed solar totals immediately reflect post-reset gain only.
        if (chargeType == CHARGE_USB && levelF >= 100.0f) {
            _dao.setHourlyAccumulator(CHARGE_SOLAR, 0.0f);
            _dao.setDailyAccumulator(CHARGE_SOLAR, 0.0f);
            _dao.clearStoredSolarGains();
        }

        // Build flush entries as fresh dicts. Appending `reading` to both
        // arrays and then mutating it would alias — the hourly entry's gu/gs
        // would get clobbered by the daily flush's totals on a wake that
        // crosses both boundaries.
        if (now - lastHr >= BG_HOURLY_INTERVAL) {
            var hourly = {
                "t"  => reading["t"],
                "b"  => reading["b"],
                "c"  => reading["c"],
                "s"  => reading["s"],
                "gu" => _dao.getHourlyAccumulator(CHARGE_USB),
                "gs" => _dao.getHourlyAccumulator(CHARGE_SOLAR)
            };
            _dao.setHourlyAccumulator(CHARGE_USB, 0.0f);
            _dao.setHourlyAccumulator(CHARGE_SOLAR, 0.0f);

            _dao.appendHourlyReading(hourly);
            meta["lastHr"] = now;
        }

        if (now - lastDy >= BG_DAILY_INTERVAL) {
            var daily = {
                "t"  => reading["t"],
                "b"  => reading["b"],
                "c"  => reading["c"],
                "s"  => reading["s"],
                "gu" => _dao.getDailyAccumulator(CHARGE_USB),
                "gs" => _dao.getDailyAccumulator(CHARGE_SOLAR)
            };
            _dao.setDailyAccumulator(CHARGE_USB, 0.0f);
            _dao.setDailyAccumulator(CHARGE_SOLAR, 0.0f);

            _dao.appendDailyReading(daily);
            meta["lastDy"] = now;
        }

        _dao.setMeta(meta);
    }

}
