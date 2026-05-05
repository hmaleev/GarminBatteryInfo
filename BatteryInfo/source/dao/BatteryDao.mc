import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

//
// BatteryDao — the one place that touches Application.Storage,
// System.getSystemStats(), and Time.now().
//
// Callers (BatteryModel, BatteryInfoBackground) construct their own DAO
// instance. Every data-fetch method honours Constants.USE_MOCK — flip it to true to
// feed the app synthetic data for simulator testing without persisting
// anything. Writes become no-ops in mock mode so mock reads stay stable
// across a session.
//
// Storage keys owned by this class:
//   "hr"       — Array of hourly readings
//   "dy"       — Array of daily readings
//   "meta"     — Dictionary { "lastHr", "lastDy" } (background boundary tracking)
//   "lastB"    — Float  (last sampled raw battery %, for delta attribution)
//   "lastC"    — Number (last non-discharging chargeType, for delta attribution)
//   "lastCT"   — Number (epoch sec of last non-discharging sample; staleness gate)
//   "accUsb"   — Float  (daily USB-gain accumulator, % points)
//   "accSol"   — Float  (daily solar-gain accumulator, % points)
//   "accHrUsb" — Float  (hourly USB-gain accumulator, % points)
//   "accHrSol" — Float  (hourly solar-gain accumulator, % points)
//
(:background)
class BatteryDao {

    // Frozen anchor for mock timestamps so the chart data doesn't shift
    // mid-session. Captured on first mock read.
    private var _mockNow as Number?;

    function initialize() {
        _mockNow = null;
    }

    // -------------------------------------------------------------------------
    // Reads
    // -------------------------------------------------------------------------

    function getHourlyReadings() as Array {
        if (Constants.USE_MOCK) { return _mockHourlyReadings(); }
        var raw = Application.Storage.getValue("hr") as Array?;
        return (raw != null) ? raw : [] as Array;
    }

    function getDailyReadings() as Array {
        if (Constants.USE_MOCK) { return _mockDailyReadings(); }
        var raw = Application.Storage.getValue("dy") as Array?;
        return (raw != null) ? raw : [] as Array;
    }

    function getMeta() as Dictionary {
        if (Constants.USE_MOCK) {
            return { "lastHr" => _mockAnchor(), "lastDy" => _mockAnchor() } as Dictionary;
        }
        var raw = Application.Storage.getValue("meta") as Dictionary?;
        if (raw != null) { return raw; }
        // First run: anchor both timestamps to now and persist, otherwise the
        // very first background wake compares `now - 0 >= 3600` and immediately
        // flushes a zero-gain hourly + daily reading.
        var n = now();
        var defaults = { "lastHr" => n, "lastDy" => n } as Dictionary;
        Application.Storage.setValue("meta", defaults);
        return defaults;
    }

    function getLastBattery() as Float? {
        if (Constants.USE_MOCK) { return 55.0f; }
        var v = Application.Storage.getValue("lastB");
        // Defensive coerce: storage may hold an old Number from prior versions.
        return (v != null) ? (v as Numeric).toFloat() : null;
    }

    function getLastChargeType() as Number {
        if (Constants.USE_MOCK) { return CHARGE_SOLAR; }
        var v = Application.Storage.getValue("lastC") as Number?;
        return (v != null) ? v : CHARGE_DISCHARGING;
    }

    function getLastChargeTime() as Number {
        if (Constants.USE_MOCK) { return 0; }
        var v = Application.Storage.getValue("lastCT") as Number?;
        return (v != null) ? v : 0;
    }

    function getDailyAccumulator(source as Number) as Float {
        if (Constants.USE_MOCK) {
            return (source == CHARGE_SOLAR) ? 12.0f : 40.0f;
        }
        var key = (source == CHARGE_SOLAR) ? "accSol" : "accUsb";
        var v = Application.Storage.getValue(key);
        return (v != null) ? (v as Numeric).toFloat() : 0.0f;
    }

    function getHourlyAccumulator(source as Number) as Float {
        if (Constants.USE_MOCK) {
            return (source == CHARGE_SOLAR) ? 2.0f : 0.0f;
        }
        var key = (source == CHARGE_SOLAR) ? "accHrSol" : "accHrUsb";
        var v = Application.Storage.getValue(key);
        return (v != null) ? (v as Numeric).toFloat() : 0.0f;
    }

    // Raw float battery level for fractional accumulation. The integer "b"
    // field on a reading still reflects what the OS displays (toNumber()), so
    // the user-visible "49%" stays in sync with the system battery widget.
    function getRawBattery() as Float {
        if (Constants.USE_MOCK) { return 55.0f; }
        var stats = System.getSystemStats();
        var b = stats.battery;
        return (b != null) ? b : 0.0f;
    }

    // Returns the same shape BatteryModel.getCurrentReading() has always returned.
    function getCurrentReading() as Dictionary {
        if (Constants.USE_MOCK) { return _mockCurrentReading(); }
        var stats  = System.getSystemStats();
        var level  = stats.battery.toNumber();
        var charge = CHARGE_DISCHARGING;
        var solar  = 0;

        // Solar must be detected independently of stats.charging. On Instinct
        // Solar the panel typically slows discharge without ever flipping the
        // charging flag — that flag is essentially "USB cable connected".
        // USB still wins when both signals are present.
        var intensity = stats.solarIntensity;
        if (stats.charging) {
            charge = CHARGE_USB;
            if (intensity != null && intensity > 0) {
                solar = intensity.toNumber();
            }
        } else if (intensity != null && intensity > 0) {
            charge = CHARGE_SOLAR;
            solar  = intensity.toNumber();
        }

        return {
            "t" => now(),
            "b" => level,
            "c" => charge,
            "s" => solar
        };
    }

    // System.Stats can't be fabricated cleanly (concrete type with fields the
    // caller reads directly). In mock mode we still hit the real system call —
    // the simulator's Simulation > Battery menu gives you knobs for the fields
    // OverviewView actually consumes (battery, charging, solarIntensity,
    // batteryInDays).
    function getSystemStats() as System.Stats {
        return System.getSystemStats();
    }

    function now() as Number {
        if (Constants.USE_MOCK) { return _mockAnchor(); }
        return Time.now().value() as Number;
    }

    // -------------------------------------------------------------------------
    // Writes
    // -------------------------------------------------------------------------

    function appendHourlyReading(reading as Dictionary) as Void {
        if (Constants.USE_MOCK) { return; }
        var raw = Application.Storage.getValue("hr") as Array?;
        var hr = (raw != null) ? raw : [] as Array;
        hr.add(reading);
        while (hr.size() > MAX_HOURLY_READINGS) {
            hr = hr.slice(1, null) as Array;
        }
        Application.Storage.setValue("hr", hr);
    }

    function appendDailyReading(reading as Dictionary) as Void {
        if (Constants.USE_MOCK) { return; }
        var raw = Application.Storage.getValue("dy") as Array?;
        var dy = (raw != null) ? raw : [] as Array;
        dy.add(reading);
        while (dy.size() > MAX_DAILY_READINGS) {
            dy = dy.slice(1, null) as Array;
        }
        Application.Storage.setValue("dy", dy);
    }

    function setMeta(meta as Dictionary) as Void {
        if (Constants.USE_MOCK) { return; }
        Application.Storage.setValue("meta", meta);
    }

    function setLastBattery(level as Float) as Void {
        if (Constants.USE_MOCK) { return; }
        Application.Storage.setValue("lastB", level);
    }

    function setLastChargeType(chargeType as Number) as Void {
        if (Constants.USE_MOCK) { return; }
        Application.Storage.setValue("lastC", chargeType);
    }

    function setLastChargeTime(t as Number) as Void {
        if (Constants.USE_MOCK) { return; }
        Application.Storage.setValue("lastCT", t);
    }

    function setDailyAccumulator(source as Number, value as Float) as Void {
        if (Constants.USE_MOCK) { return; }
        var key = (source == CHARGE_SOLAR) ? "accSol" : "accUsb";
        Application.Storage.setValue(key, value);
    }

    function setHourlyAccumulator(source as Number, value as Float) as Void {
        if (Constants.USE_MOCK) { return; }
        var key = (source == CHARGE_SOLAR) ? "accHrSol" : "accHrUsb";
        Application.Storage.setValue(key, value);
    }

    // Wipes the per-reading "gs" (solar gain) field across every stored hourly
    // and daily reading. Used when a full USB top-up supersedes prior solar
    // contribution; chart totals then reflect only post-reset solar gain.
    function clearStoredSolarGains() as Void {
        if (Constants.USE_MOCK) { return; }
        var hr = Application.Storage.getValue("hr") as Array?;
        if (hr != null) {
            for (var i = 0; i < hr.size(); i++) {
                var r = hr[i] as Dictionary;
                r["gs"] = 0.0f;
            }
            Application.Storage.setValue("hr", hr);
        }
        var dy = Application.Storage.getValue("dy") as Array?;
        if (dy != null) {
            for (var i = 0; i < dy.size(); i++) {
                var r = dy[i] as Dictionary;
                r["gs"] = 0.0f;
            }
            Application.Storage.setValue("dy", dy);
        }
    }

    // -------------------------------------------------------------------------
    // Mock data
    // -------------------------------------------------------------------------

    // Session-stable "now" so mock timestamps don't drift during a session.
    private function _mockAnchor() as Number {
        if (_mockNow == null) {
            _mockNow = Time.now().value() as Number;
        }
        return _mockNow;
    }

    // 24 hourly readings ending at the mock anchor.
    // Battery drifts 70 → 47, with a midday solar charging block (indices 6–9)
    // and an evening USB block (indices 18–20).
    private function _mockHourlyReadings() as Array {
        var anchor = _mockAnchor();
        var out    = [] as Array;
        for (var i = 0; i < 24; i++) {
            var c  = CHARGE_DISCHARGING;
            var s  = 0;
            var gu = 0;
            var gs = 0;
            if (i >= 6 && i <= 9) {
                c  = CHARGE_SOLAR;
                s  = 40;
                gs = 2;
            } else if (i >= 18 && i <= 20) {
                c  = CHARGE_USB;
                gu = 5;
            }
            out.add({
                "t"  => anchor - (23 - i) * 3600,
                "b"  => 70 - i,
                "c"  => c,
                "s"  => s,
                "gu" => gu,
                "gs" => gs
            });
        }
        return out;
    }

    // 7 daily readings ending at the mock anchor.
    private function _mockDailyReadings() as Array {
        var anchor = _mockAnchor();
        var out    = [] as Array;
        for (var i = 0; i < 7; i++) {
            out.add({
                "t"  => anchor - (6 - i) * 86400,
                "b"  => 50 + (i % 3) * 10,
                "c"  => CHARGE_DISCHARGING,
                "s"  => 0,
                "gu" => 6 + i,
                "gs" => 3 + i * 2
            });
        }
        return out;
    }

    private function _mockCurrentReading() as Dictionary {
        return {
            "t" => _mockAnchor(),
            "b" => 55,
            "c" => CHARGE_DISCHARGING,
            "s" => 0
        };
    }

}
