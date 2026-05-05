import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;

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
    private var _hourlyData as Array?;
    private var _dailyData  as Array?;

    function initialize() {
        _dao        = new BatteryDao();
        _hourlyData = null;
        _dailyData  = null;
    }

    // Invalidates the lazy slice caches so the next _hourly() / _daily() call
    // re-reads from Storage. Call from a view's onShow() to pick up readings
    // written by the background process while the foreground app was running.
    function refresh() as Void {
        _hourlyData = null;
        _dailyData  = null;
    }

    // Lazy loaders — the glance path only needs hourly, so loading daily
    // eagerly wastes memory on a process with a tight budget.
    private function _hourly() as Array {
        if (_hourlyData == null) { _hourlyData = _dao.getHourlyReadings(); }
        return _hourlyData;
    }

    private function _daily() as Array {
        if (_dailyData == null) { _dailyData = _dao.getDailyReadings(); }
        return _dailyData;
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
        var data   = _hourly();
        var result = [] as Array;
        for (var i = 0; i < data.size(); i++) {
            var r = data[i] as Dictionary;
            if ((r["t"] as Number) > cutoff) {
                result.add(r);
            }
        }
        return result;
    }

    // Returns readings from the last `days` days, oldest first.
    function getDailySlice(days as Number) as Array {
        var cutoff = _dao.now() - (days * 86400);
        var data   = _daily();
        var result = [] as Array;
        for (var i = 0; i < data.size(); i++) {
            var r = data[i] as Dictionary;
            if ((r["t"] as Number) > cutoff) {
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

    // Battery % lost from local midnight today until now.
    // Positive = net discharge, negative = net gain. Null if no reading
    // exists from today (e.g. fresh install before the first hourly sample).
    function getDailyDischargePercent() as Float or Null {
        var now      = _dao.now();
        var info     = Gregorian.info(new Time.Moment(now), Time.FORMAT_SHORT);
        var midnight = now - (info.hour * 3600 + info.min * 60 + info.sec);

        var data  = _hourly();
        var first = null;
        for (var i = 0; i < data.size(); i++) {
            var r = data[i] as Dictionary;
            if ((r["t"] as Number) >= midnight) {
                first = r;
                break;
            }
        }
        if (first == null) { return null; }

        var current = _dao.getCurrentReading();
        return (first["b"] as Numeric).toFloat() - (current["b"] as Numeric).toFloat();
    }

    // Formats a daily-discharge value (positive = lost) as "-N%" / "+N%" / "0%" / "---".
    static function formatDischargePercent(value as Numeric or Null) as String {
        if (value == null) {
            return "---";
        }
        var f = value.toFloat();
        var rounded = (f >= 0.0f) ? (f + 0.5f).toNumber() : -(((-f) + 0.5f).toNumber());
        if (rounded == 0)  { return "0%"; }
        if (rounded > 0)   { return "-" + rounded.format("%d") + "%"; }
        return "+" + (-rounded).format("%d") + "%";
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

    // Formats Garmin's batteryInDays estimate (System.Stats) as a human string.
    // "CHG" while charging; "<1d" for sub-day; "Nd" / "N.Nd" otherwise.
    static function formatDaysRemaining(days as Float or Null, charging as Boolean) as String {
        if (charging) { return "CHG"; }
        if (days == null) { return "---"; }
        var d = days.toFloat();
        if (d < 1.0f) { return "<1d"; }
        if (d < 10.0f) { return d.format("%.1f") + "d"; }
        return d.format("%.0f") + "d";
    }

    // Returns cumulative USB and solar charge gains over the last `days` days.
    // Sums the "gu" (USB) and "gs" (solar) fields stored in daily readings.
    // Returns { "usb" => Number, "sol" => Number } in battery % points.
    function getChargeGains(days as Number) as Dictionary {
        var slice = getDailySlice(days);
        var usb = 0.0f;
        var sol = 0.0f;
        for (var i = 0; i < slice.size(); i++) {
            var r = slice[i] as Dictionary;
            var gu = r["gu"];
            var gs = r["gs"];
            if (gu != null) { usb += (gu as Numeric).toFloat(); }
            if (gs != null) { sol += (gs as Numeric).toFloat(); }
        }
        usb += _dao.getDailyAccumulator(CHARGE_USB);
        sol += _dao.getDailyAccumulator(CHARGE_SOLAR);
        return { "usb" => usb, "sol" => sol };
    }

    // Hourly counterpart to getChargeGains — single slice scan returning both
    // USB and solar gains so chart footers don't iterate the slice twice.
    function getHourlyChargeGains(hours as Number) as Dictionary {
        var slice = getHourlySlice(hours);
        var usb = 0.0f;
        var sol = 0.0f;
        for (var i = 0; i < slice.size(); i++) {
            var r = slice[i] as Dictionary;
            var gu = r["gu"];
            var gs = r["gs"];
            if (gu != null) { usb += (gu as Numeric).toFloat(); }
            if (gs != null) { sol += (gs as Numeric).toFloat(); }
        }
        usb += _dao.getHourlyAccumulator(CHARGE_USB);
        sol += _dao.getHourlyAccumulator(CHARGE_SOLAR);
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

    // Formats a rate (given in %/h) as "+X.X%/d" / "-X.X%/d" / "---".
    static function formatRatePerDay(ratePerHour as Float or Null) as String {
        if (ratePerHour == null) {
            return "---";
        }
        var perDay = ratePerHour * 24.0f;
        var prefix = (perDay >= 0.0f) ? "+" : "";
        return prefix + perDay.format("%.1f") + "%/d";
    }

    // Formats a battery-percent gain as "+N%" / "---".
    // Accepts Float (fractional accumulator) or Number (legacy). Anything that
    // would round to 0 renders as "---" — sub-half-percent trickle isn't worth
    // a "+0%" line, but the underlying value still accumulates over time.
    static function formatPercent(value as Numeric or Null) as String {
        if (value == null) {
            return "---";
        }
        var f = value.toFloat();
        if (f < 0.5f) {
            return "---";
        }
        var rounded = (f + 0.5f).toNumber();
        return "+" + rounded.format("%d") + "%";
    }

    // Formats solar/USB gains as "S+x% U+x%". Either side is omitted when its
    // value rounds to "---" (sub-0.5% per formatPercent). Returns "" when both
    // are below the threshold so callers can skip the draw entirely.
    static function formatSourceGains(sol as Float, usb as Float) as String {
        var solStr = formatPercent(sol);
        var usbStr = formatPercent(usb);
        var hasSol = !solStr.equals("---");
        var hasUsb = !usbStr.equals("---");
        if (hasSol && hasUsb) { return "S" + solStr + " U" + usbStr; }
        if (hasSol)           { return "S" + solStr; }
        if (hasUsb)           { return "U" + usbStr; }
        return "";
    }

}
