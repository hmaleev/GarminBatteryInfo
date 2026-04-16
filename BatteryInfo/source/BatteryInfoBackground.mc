import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;

// Interval thresholds in seconds.
const BG_HOURLY_INTERVAL = 3600;
const BG_DAILY_INTERVAL  = 86400;

//
// BatteryInfoBackground — wakes via a temporal event registered in
// BatteryInfoApp.onStart(). Records battery readings to Application.Storage.
// Must NOT reference WatchUi or Graphics.
//
(:background)
class BatteryInfoBackground extends System.ServiceDelegate {

    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        // Temporal events are one-shot — re-register for the next wake.
        Background.registerForTemporalEvent(new Time.Duration(15 * 60));

        var now = Time.now().value() as Number;

        // Cast Storage values to concrete types before indexing.
        var metaRaw = Application.Storage.getValue("meta") as Dictionary?;
        var meta = (metaRaw != null)
            ? metaRaw
            : { "lastHr" => 0, "lastDy" => 0 } as Dictionary;

        var lastHr = meta["lastHr"] as Number;
        var lastDy = meta["lastDy"] as Number;

        var reading = _buildReading(now);
        var level      = reading["b"] as Number;
        var chargeType = reading["c"] as Number;

        // Accumulate charge gains since the last wake.
        // Only count positive battery deltas (actual charging, not noise).
        var lastB = Application.Storage.getValue("lastB") as Number?;
        if (lastB != null) {
            var delta = level - lastB;
            if (delta > 0) {
                if (chargeType == CHARGE_USB) {
                    var acc = Application.Storage.getValue("accUsb") as Number?;
                    Application.Storage.setValue("accUsb", (acc != null ? acc : 0) + delta);
                } else if (chargeType == CHARGE_SOLAR) {
                    var acc = Application.Storage.getValue("accSol") as Number?;
                    Application.Storage.setValue("accSol", (acc != null ? acc : 0) + delta);
                }
            }
        }
        Application.Storage.setValue("lastB", level);

        if (now - lastHr >= BG_HOURLY_INTERVAL) {
            var hrRaw = Application.Storage.getValue("hr") as Array?;
            var hr = (hrRaw != null) ? hrRaw : [] as Array;
            hr.add(reading);
            while (hr.size() > MAX_HOURLY_READINGS) {
                hr = hr.slice(1, null) as Array;
            }
            Application.Storage.setValue("hr", hr);
            meta["lastHr"] = now;
        }

        if (now - lastDy >= BG_DAILY_INTERVAL) {
            // Flush accumulated charge gains into the daily record, then reset.
            var accUsb = Application.Storage.getValue("accUsb") as Number?;
            var accSol = Application.Storage.getValue("accSol") as Number?;
            reading["gu"] = (accUsb != null) ? accUsb : 0;
            reading["gs"] = (accSol != null) ? accSol : 0;
            Application.Storage.setValue("accUsb", 0);
            Application.Storage.setValue("accSol", 0);

            var dyRaw = Application.Storage.getValue("dy") as Array?;
            var dy = (dyRaw != null) ? dyRaw : [] as Array;
            dy.add(reading);
            while (dy.size() > MAX_DAILY_READINGS) {
                dy = dy.slice(1, null) as Array;
            }
            Application.Storage.setValue("dy", dy);
            meta["lastDy"] = now;
        }

        Application.Storage.setValue("meta", meta);
    }

    private function _buildReading(now as Number) as Dictionary {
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
            "t" => now,
            "b" => level,
            "c" => charge,
            "s" => solar
        };
    }

}
