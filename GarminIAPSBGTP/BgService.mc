import Toybox.Lang;
using Toybox.System;
using Toybox.Background;
using Toybox.Communications;
using Toybox.Time;
using Toybox.ActivityMonitor;

// Separate iAPS UUID: activity telemetry also requests a fresh display-only status.
(:background)
class BgService extends System.ServiceDelegate {
    function initialize() { ServiceDelegate.initialize(); }

    function onTemporalEvent() as Void {
        var hr = readHrPairs(600);
        var info = ActivityMonitor.getInfo();
        var payload = {
            "boostActivity" => 1,
            "t" => Time.now().value(),
            "cum" => (info != null && info.steps != null) ? info.steps : -1,
            "hr" => hr
        };
        Communications.transmit(payload, null, new IAPSStatusListener());
    }

    function readHrPairs(seconds as Number) as Array {
        var out = [];
        var it = ActivityMonitor.getHeartRateHistory(new Time.Duration(seconds), false);
        if (it == null) { return out; }
        var sample = it.next();
        while (sample != null) {
            var hr = sample.heartRate;
            if (hr != null && hr != ActivityMonitor.INVALID_HR_SAMPLE && sample.when != null) {
                out.add([sample.when.value(), hr]);
                if (out.size() > 20) { out = out.slice(1, null); }
            }
            sample = it.next();
        }
        return out;
    }

    function onPhoneAppMessage(msg as Communications.PhoneAppMessage) as Void {
        var obj = msg.data as Object?;
        if (!(obj instanceof Dictionary)) { Background.exit(null); return; }
        var s = obj as Dictionary;
        var source = field(s, "source");
        if (source == null || !source.equals("iaps-bgtp-v1")) { Background.exit(null); return; }
        var units = field(s, "units_hint");
        var isf = field(s, "isf");
        if (isf != null && units != null && units.equals("mmol")) { isf = isf / 18.0; }
        Background.exit({
            "bg" => field(s, "sgv"), "dir" => field(s, "direction"), "delta" => field(s, "delta"),
            "sgvMs" => field(s, "glucoseDate"),
            "iob" => field(s, "iob"), "cob" => null, "tbr" => field(s, "tbr"),
            "loop" => field(s, "loop"), "loopMs" => field(s, "date"), "isf" => isf, "units" => units,
            "boostEnabled" => field(s, "boostEnabled"), "boostPhase" => field(s, "boostPhase"),
            "boostDose" => field(s, "boostDose"), "boostDoseTone" => field(s, "boostDoseTone"),
            "boostDate" => field(s, "boostDate"), "tbrUntil" => field(s, "tbrUntil"),
            "ok" => true, "code" => 200
        });
    }

    function field(d as Dictionary, key as String) {
        return d.hasKey(key) ? d[key] : null;
    }
}

(:background)
class IAPSStatusListener extends Communications.ConnectionListener {
    function initialize() { ConnectionListener.initialize(); }
    function onComplete() as Void { Background.exit(null); }
    function onError() as Void { Background.exit(null); }
}
