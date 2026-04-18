import Toybox.Lang;
import Toybox.System;

// Charging type constants (module-level, visible across all source files)
const CHARGE_DISCHARGING = 0;
const CHARGE_USB         = 1;
const CHARGE_SOLAR       = 2;

// Storage limits
const MAX_HOURLY_READINGS = 25;   // covers 24 h + 1
const MAX_DAILY_READINGS  = 8;    // covers 7 d + 1

// Minimum elapsed time (in hours) before a rate is considered valid
const MIN_RATE_HOURS = 0.1f;      // 6 minutes

//
// BatteryModel — views' single point of access for battery data.
// Owns the high-level query API (slices, rates, gains) and pure calculation
// helpers. Raw Storage I/O and System/Time access live in BatteryDao, which
// this class holds and delegates to.
//
class BatteryModel {

    private var _dao        as BatteryDao;
    private var _hourlyData as Array;
    private var _dailyData  as Array;

    function initialize() {
        _dao        = new BatteryDao();
        _hourlyData = _dao.getHourlyReadings();
        _dailyData  = _dao.getDailyReadings();
    }

    // -------------------------------------------------------------------------
    // Current reading
    // -------------------------------------------------------------------------

    // Returns a fresh reading Dict from the live system stats.
    // Keys: "t" (Long), "b" (Number), "c" (Number), "s" (Number)
    function getCurrentReading() as Dictionary {
        return _dao.getCurrentReading();
    }

    // Returns System.Stats directly for fields not stored per-reading
    // (batteryInDays, solarIntensity as live Float).
    function getSystemStats() as System.Stats {
        return _dao.getSystemStats();
    }

    // -------------------------------------------------------------------------
    // Storage read / slices
    // -------------------------------------------------------------------------

    // Returns readings from the last `hours` hours, oldest first.
    function getHourlySlice(hours as Number) as Array {
        var cutoff = _dao.now() - (hours * 3600);
        var result = [] as Array;
        for (var i = 0; i < _hourlyData.size(); i++) {
            var r = _hourlyData[i] as Dictionary;
            if ((r["t"] as Number) > cutoff) {
                result.add(r);
            }
        }
        return result;
    }

    // Returns readings from the last `days` days, oldest first.
    function getDailySlice(days as Number) as Array {
        var cutoff = _dao.now() - (days * 86400);
        var result = [] as Array;
        for (var i = 0; i < _dailyData.size(); i++) {
            var r = _dailyData[i] as Dictionary;
            if ((r["t"] as Number) >= cutoff) {
                result.add(r);
            }
        }
        return result;
    }

    // -------------------------------------------------------------------------
    // Calculations
    // -------------------------------------------------------------------------

    // Returns the rate in %/h for the given slice (negative = discharge).
    // Returns null if data is insufficient.
    function calculateRate(slice as Array) as Float or Null {
        if (slice.size() < 2) {
            return null;
        }
        var first = slice[0];
        var last  = slice[slice.size() - 1];
        var elapsedSec = ((last["t"] as Number) - (first["t"] as Number)).toFloat();
        var elapsedHr  = elapsedSec / 3600.0f;
        if (elapsedHr < MIN_RATE_HOURS) {
            return null;
        }
        return (last["b"] - first["b"]).toFloat() / elapsedHr;
    }

    // Returns estimated remaining hours given current battery % and discharge rate (%/h).
    // Rate must be negative (discharging). Returns null if charging or rate invalid.
    function estimateRemainingHours(batteryPct as Number, ratePerHour as Float or Null) as Float or Null {
        if (ratePerHour == null || ratePerHour >= 0.0f) {
            return null;
        }
        return batteryPct.toFloat() / (-ratePerHour);
    }

    // Average discharge rate (%/h) over the given window.
    // Returns the rate only when it's negative (net discharge); returns null
    // for zero-or-positive rates so DSC rows render "---" during net charging.
    function getAverageDischargeRate(hours as Number) as Float or Null {
        var rate = calculateRate(getHourlySlice(hours));
        if (rate == null || rate >= 0.0f) {
            return null;
        }
        return rate;
    }

    // Battery % gained from a specific charge source over the last `hours` hours.
    // Sums the per-hour accumulator field ("gu" for USB, "gs" for solar) across
    // the hourly slice and adds the live partial-hour accumulator from the DAO.
    // `source` must be CHARGE_USB or CHARGE_SOLAR.
    function getSourceGain(hours as Number, source as Number) as Number {
        var key;
        if (source == CHARGE_USB) {
            key = "gu";
        } else if (source == CHARGE_SOLAR) {
            key = "gs";
        } else {
            return 0;
        }

        var slice = getHourlySlice(hours);
        var total = 0;
        for (var i = 0; i < slice.size(); i++) {
            var r = slice[i] as Dictionary;
            var v = r[key];
            if (v != null) { total += v as Number; }
        }
        total += _dao.getHourlyAccumulator(source);
        return total;
    }

    // Picks the best available discharge rate for the life estimate (6h → 12h → 24h → 3h → 1h).
    // Only negative rates (net discharge) are considered valid for estimation.
    function getBestRate() as Float or Null {
        var windows = [6, 12, 24, 3, 1] as Array;
        for (var i = 0; i < windows.size(); i++) {
            var rate = calculateRate(getHourlySlice(windows[i]));
            if (rate != null && rate < 0.0f) {
                return rate;
            }
        }
        return null;
    }

    // Formats a remaining-hours value as a human-readable string.
    static function formatRemaining(hours as Float or Null, charging as Boolean) as String {
        if (charging) {
            return "CHG";
        }
        if (hours == null) {
            return "---";
        }
        if (hours >= 24.0f) {
            var days = hours / 24.0f;
            return days.format("%.1f") + "d";
        }
        var h = hours.toNumber();
        var m = ((hours - h) * 60).toNumber();
        return Lang.format("$1$h $2$m", [h, m]);
    }

    // Returns cumulative USB and solar charge gains over the last `days` days.
    // Sums the "gu" (USB) and "gs" (solar) fields stored in daily readings.
    // Returns { "usb" => Number, "sol" => Number } in battery % points.
    function getChargeGains(days as Number) as Dictionary {
        var slice = getDailySlice(days);
        var usb = 0;
        var sol = 0;
        for (var i = 0; i < slice.size(); i++) {
            var r = slice[i] as Dictionary;
            var gu = r["gu"];
            var gs = r["gs"];
            if (gu != null) { usb += gu as Number; }
            if (gs != null) { sol += gs as Number; }
        }
        return { "usb" => usb, "sol" => sol };
    }

    // Formats a rate value as "+X.X%/h" / "-X.X%/h" / "---".
    static function formatRate(rate as Float or Null) as String {
        if (rate == null) {
            return "---";
        }
        var prefix = (rate >= 0.0f) ? "+" : "";
        return prefix + rate.format("%.1f") + "%/h";
    }

    // Formats a battery-percent gain as "+N%" / "---".
    // Null or zero-or-negative values render as "---" (no gain to report).
    static function formatPercent(value as Number or Null) as String {
        if (value == null || value <= 0) {
            return "---";
        }
        return "+" + value.format("%d") + "%";
    }

}
