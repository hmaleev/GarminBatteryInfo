import Toybox.Application;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

//
// BatteryDao — the one place that touches Application.Storage,
// System.getSystemStats(), and Time.now().
//
// Callers (BatteryModel, BatteryInfoBackground) construct their own DAO
// instance. Every data-fetch method honours USE_MOCK — flip it to true to
// feed the app synthetic data for simulator testing without persisting
// anything. Writes become no-ops in mock mode so mock reads stay stable
// across a session.
//
// Storage keys owned by this class:
//   "hr"       — Array of hourly readings
//   "dy"       — Array of daily readings
//   "meta"     — Dictionary { "lastHr", "lastDy" } (background boundary tracking)
//   "lastB"    — Number (last sampled battery %, for delta attribution)
//   "accUsb"   — Number (daily USB-gain accumulator, % points)
//   "accSol"   — Number (daily solar-gain accumulator, % points)
//   "accHrUsb" — Number (hourly USB-gain accumulator, % points)
//   "accHrSol" — Number (hourly solar-gain accumulator, % points)
//
(:background)
class BatteryDao {

    // Flip to true to feed the app mock data for simulator testing.
    // Writes are no-ops in mock mode — nothing persists.
    private const USE_MOCK = false;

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
        if (USE_MOCK) { return _mockHourlyReadings(); }
        var raw = Application.Storage.getValue("hr") as Array?;
        return (raw != null) ? raw : [] as Array;
    }

    function getDailyReadings() as Array {
        if (USE_MOCK) { return _mockDailyReadings(); }
        var raw = Application.Storage.getValue("dy") as Array?;
        return (raw != null) ? raw : [] as Array;
    }

    function getMeta() as Dictionary {
        if (USE_MOCK) {
            return { "lastHr" => _mockAnchor(), "lastDy" => _mockAnchor() } as Dictionary;
        }
        var raw = Application.Storage.getValue("meta") as Dictionary?;
        return (raw != null) ? raw : { "lastHr" => 0, "lastDy" => 0 } as Dictionary;
    }

    function getLastBattery() as Number? {
        if (USE_MOCK) { return 55; }
        return Application.Storage.getValue("lastB") as Number?;
    }

    function getDailyAccumulator(source as Number) as Number {
        if (USE_MOCK) {
            return (source == CHARGE_SOLAR) ? 12 : 40;
        }
        var key = (source == CHARGE_SOLAR) ? "accSol" : "accUsb";
        var v = Application.Storage.getValue(key) as Number?;
        return (v != null) ? v : 0;
    }

    function getHourlyAccumulator(source as Number) as Number {
        if (USE_MOCK) {
            return (source == CHARGE_SOLAR) ? 2 : 0;
        }
        var key = (source == CHARGE_SOLAR) ? "accHrSol" : "accHrUsb";
        var v = Application.Storage.getValue(key) as Number?;
        return (v != null) ? v : 0;
    }

    // Returns the same shape BatteryModel.getCurrentReading() has always returned.
    function getCurrentReading() as Dictionary {
        if (USE_MOCK) { return _mockCurrentReading(); }
        var stats  = System.getSystemStats();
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
        if (USE_MOCK) { return _mockAnchor(); }
        return Time.now().value() as Number;
    }

    // -------------------------------------------------------------------------
    // Writes
    // -------------------------------------------------------------------------

    function appendHourlyReading(reading as Dictionary) as Void {
        if (USE_MOCK) { return; }
        var raw = Application.Storage.getValue("hr") as Array?;
        var hr = (raw != null) ? raw : [] as Array;
        hr.add(reading);
        while (hr.size() > MAX_HOURLY_READINGS) {
            hr = hr.slice(1, null) as Array;
        }
        Application.Storage.setValue("hr", hr);
    }

    function appendDailyReading(reading as Dictionary) as Void {
        if (USE_MOCK) { return; }
        var raw = Application.Storage.getValue("dy") as Array?;
        var dy = (raw != null) ? raw : [] as Array;
        dy.add(reading);
        while (dy.size() > MAX_DAILY_READINGS) {
            dy = dy.slice(1, null) as Array;
        }
        Application.Storage.setValue("dy", dy);
    }

    function setMeta(meta as Dictionary) as Void {
        if (USE_MOCK) { return; }
        Application.Storage.setValue("meta", meta);
    }

    function setLastBattery(level as Number) as Void {
        if (USE_MOCK) { return; }
        Application.Storage.setValue("lastB", level);
    }

    function setDailyAccumulator(source as Number, value as Number) as Void {
        if (USE_MOCK) { return; }
        var key = (source == CHARGE_SOLAR) ? "accSol" : "accUsb";
        Application.Storage.setValue(key, value);
    }

    function setHourlyAccumulator(source as Number, value as Number) as Void {
        if (USE_MOCK) { return; }
        var key = (source == CHARGE_SOLAR) ? "accHrSol" : "accHrUsb";
        Application.Storage.setValue(key, value);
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
            "c" => CHARGE_SOLAR,
            "s" => 40
        };
    }

}
