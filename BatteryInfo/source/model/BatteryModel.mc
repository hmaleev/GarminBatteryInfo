import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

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
// BatteryModel — owns all data access, storage I/O, and calculations.
// Views receive a reference to this object and call its query methods;
// they never read Storage directly.
//
class BatteryModel {

    private var _hourlyData as Array;
    private var _dailyData  as Array;

    function initialize() {
        var hr = Application.Storage.getValue("hr");
        _hourlyData = (hr != null) ? hr : [] as Array;

        var dy = Application.Storage.getValue("dy");
        _dailyData = (dy != null) ? dy : [] as Array;
    }

    // -------------------------------------------------------------------------
    // Current reading
    // -------------------------------------------------------------------------

    // Returns a fresh reading Dict from the live system stats.
    // Keys: "t" (Long), "b" (Number), "c" (Number), "s" (Number)
    function getCurrentReading() as Dictionary {
        var stats  = System.getSystemStats();
        var now    = Time.now().value() as Number;
        var level  = stats.battery.toNumber();
        var charge = CHARGE_DISCHARGING;
        var solar  = 0;

        if (stats.charging) {
            var intensity = stats.solarIntensity;
            if (intensity != null && intensity > 0) {
                charge = CHARGE_SOLAR;
                solar  = intensity.toNumber();
            } else {
                charge = CHARGE_USB;
            }
        }

        return {
            "t" => now,
            "b" => level,
            "c" => charge,
            "s" => solar
        };
    }

    // Returns System.Stats directly for fields not stored per-reading
    // (batteryInDays, solarIntensity as live Float).
    function getSystemStats() as System.Stats {
        return System.getSystemStats();
    }

    // -------------------------------------------------------------------------
    // Storage write
    // -------------------------------------------------------------------------

    function addHourlyReading(reading as Dictionary) as Void {
        _hourlyData.add(reading);
        while (_hourlyData.size() > MAX_HOURLY_READINGS) {
            _hourlyData = _hourlyData.slice(1, null);
        }
        Application.Storage.setValue("hr", _hourlyData);
    }

    function addDailyReading(reading as Dictionary) as Void {
        _dailyData.add(reading);
        while (_dailyData.size() > MAX_DAILY_READINGS) {
            _dailyData = _dailyData.slice(1, null);
        }
        Application.Storage.setValue("dy", _dailyData);
    }

    function save() as Void {
        Application.Storage.setValue("hr", _hourlyData);
        Application.Storage.setValue("dy", _dailyData);
    }

    // -------------------------------------------------------------------------
    // Storage read / slices
    // -------------------------------------------------------------------------

    // Returns readings from the last `hours` hours, oldest first.
    function getHourlySlice(hours as Number) as Array {
        var now    = Time.now().value() as Number;
        var cutoff = now - (hours * 3600);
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
        var now    = Time.now().value() as Number;
        var cutoff = now - (days * 86400);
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

}
