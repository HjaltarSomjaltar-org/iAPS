import Toybox.Lang;
using Toybox.System;
using Toybox.Background;
using Toybox.Communications;

// Only iAPS sends data to this separate app UUID. Status request is read-only.
(:background)
class BgService extends System.ServiceDelegate {
    function initialize() { ServiceDelegate.initialize(); }

    function onTemporalEvent() as Void {
        Communications.transmit("status", null, new IAPSStatusListener());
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
