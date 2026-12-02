// Displays › Night light: the switch, how warm, and when it comes on (yourself, at set
// times, or sunset to sunrise where you are). The daytime colour and the fade are behind
// "Day colour and fade". NightModeService (hyprsunset), settings in
// SessionData.
import QtQuick
import qs.Common
import qs.Services
import "parts"

Column {
    id: night
    property var row: ({})
    property var ui: null
    property var controller: null

    property bool moreOpen: false

    width: parent ? parent.width : 400

    readonly property bool available: NightModeService.gammaControlAvailable
    readonly property bool auto: SessionData.nightModeAutoEnabled
    readonly property string when: !auto ? "manual" : SessionData.nightModeAutoMode === "location" ? "location" : "time"

    function hhmm(h, m) { return String(h).padStart(2, "0") + ":" + String(m).padStart(2, "0"); }
    function parseTime(t) {
        const m = /^\s*(\d{1,2})(?::|\.|h)?(\d{2})?\s*$/.exec(t);
        if (!m)
            return null;
        const h = parseInt(m[1]), min = parseInt(m[2] || "0");
        return h < 24 && min < 60 ? [h, min] : null;
    }
    function isoTime(iso) {
        const d = new Date(iso);
        return iso && !isNaN(d.getTime()) ? Qt.formatTime(d, "HH:mm") : "";
    }
    // Automatic on means on now (and off when it goes back to yourself), as before.
    function setAuto(on) {
        if (on !== NightModeService.nightModeEnabled)
            NightModeService.toggleNightMode();
        SessionData.setNightModeAutoEnabled(on);
    }
    function choose(v) {
        if (v === "manual") {
            if (auto)
                setAuto(false);
            return;
        }
        SessionData.setNightModeAutoMode(v);
        if (!auto)
            setAuto(true);
    }

    Switchline {
        ui: night.ui
        label: "Night light"
        detail: {
            if (!night.available)
                return "Not available on this system";
            if (!NightModeService.nightModeEnabled)
                return night.auto ? "Off for now; it comes on by itself" : "Off";
            if (night.auto && NightModeService.gammaCurrentTemp > 0)
                return "On · " + NightModeService.gammaCurrentTemp + " K now";
            return "On";
        }
        checked: NightModeService.nightModeEnabled
        onToggled: if (night.available) NightModeService.toggleNightMode()
    }

    Column {
        visible: night.available
        width: night.width

        SetSlider {
            ui: night.ui
            label: night.auto ? "Colour at night" : "Colour"
            hint: "Lower is warmer"
            from: 1000
            to: 6000
            step: 100
            value: SessionData.nightModeTemperature
            format: v => Math.round(v) + " K"
            onCommitted: v => {
                SessionData.setNightModeTemperature(v);
                if (SessionData.nightModeHighTemperature < v)
                    SessionData.setNightModeHighTemperature(v);
            }
        }
        SetChoice {
            ui: night.ui
            label: "Turn on"
            options: [["manual", "Myself"], ["time", "At set times"], ["location", "Sunset to sunrise"]]
            value: night.when
            onChosen: v => night.choose(v)
        }

        // At set times.
        SetField {
            visible: night.when === "time"
            ui: night.ui
            label: "From"
            mono: true
            fieldWidth: 90
            placeholder: "20:00"
            text: night.hhmm(SessionData.nightModeStartHour, SessionData.nightModeStartMinute)
            onCommitted: t => {
                const v = night.parseTime(t);
                if (!v)
                    return;
                SessionData.setNightModeStartHour(v[0]);
                SessionData.setNightModeStartMinute(v[1]);
            }
        }
        SetField {
            visible: night.when === "time"
            ui: night.ui
            label: "Until"
            mono: true
            fieldWidth: 90
            placeholder: "06:00"
            text: night.hhmm(SessionData.nightModeEndHour, SessionData.nightModeEndMinute)
            onCommitted: t => {
                const v = night.parseTime(t);
                if (!v)
                    return;
                SessionData.setNightModeEndHour(v[0]);
                SessionData.setNightModeEndMinute(v[1]);
            }
        }

        // Sunset to sunrise: where you are.
        SetToggle {
            visible: night.when === "location"
            ui: night.ui
            label: "Find my location automatically"
            hint: SessionData.nightModeUseIPLocation ? "From your internet address" : "Or enter it below"
            checked: SessionData.nightModeUseIPLocation
            onToggled: on => SessionData.setNightModeUseIPLocation(on)
        }
        SetField {
            visible: night.when === "location" && !SessionData.nightModeUseIPLocation
            ui: night.ui
            label: "Latitude"
            mono: true
            fieldWidth: 130
            placeholder: "51.5"
            text: SessionData.latitude !== 0 ? String(SessionData.latitude) : ""
            onCommitted: t => {
                const v = parseFloat(t);
                if (!isNaN(v) && v >= -90 && v <= 90) {
                    SessionData.setLatitude(v);
                    SessionData.setNightModeLocationName("");
                }
            }
        }
        SetField {
            visible: night.when === "location" && !SessionData.nightModeUseIPLocation
            ui: night.ui
            label: "Longitude"
            mono: true
            fieldWidth: 130
            placeholder: "-0.12"
            text: SessionData.longitude !== 0 ? String(SessionData.longitude) : ""
            onCommitted: t => {
                const v = parseFloat(t);
                if (!isNaN(v) && v >= -180 && v <= 180) {
                    SessionData.setLongitude(v);
                    SessionData.setNightModeLocationName("");
                }
            }
        }
        Line {
            readonly property string sunset: night.isoTime(NightModeService.gammaSunsetTime)
            readonly property string sunrise: night.isoTime(NightModeService.gammaSunriseTime)
            visible: night.when === "location" && (!!sunset || !!sunrise)
            ui: night.ui
            icon: NightModeService.gammaIsDay ? "wb_twilight" : "bedtime"
            title: [sunset ? "Sunset " + sunset : "", sunrise ? "Sunrise " + sunrise : ""].filter(x => x).join(" · ")
            detail: SessionData.nightModeLocationName || ""
        }

        // Rarely changed: the daytime colour and how long the change takes.
        Line {
            visible: night.auto
            ui: night.ui
            icon: "tune"
            title: "Day colour and fade"
            detail: Math.max(SessionData.nightModeHighTemperature, SessionData.nightModeTemperature) + " K by day · "
                    + (SessionData.nightModeTransitionMinutes > 0 ? SessionData.nightModeTransitionMinutes + " min fade" : "no fade")
            buttons: [{ icon: night.moreOpen ? "expand_less" : "expand_more", key: "more" }]
            onClicked: night.moreOpen = !night.moreOpen
            onPressed: key => night.moreOpen = !night.moreOpen
        }
        SetSlider {
            visible: night.auto && night.moreOpen
            ui: night.ui
            label: "Colour by day"
            hint: "6500 K is no change"
            from: SessionData.nightModeTemperature
            to: 10000
            step: 100
            value: Math.max(SessionData.nightModeHighTemperature, SessionData.nightModeTemperature)
            format: v => Math.round(v) + " K"
            onCommitted: v => SessionData.setNightModeHighTemperature(v)
        }
        SetSlider {
            visible: night.auto && night.moreOpen
            ui: night.ui
            label: "Fade"
            hint: "How long the change takes"
            from: 0
            to: 180
            step: 5
            value: SessionData.nightModeTransitionMinutes
            format: v => v > 0 ? Math.round(v) + " min" : "None"
            onCommitted: v => SessionData.setNightModeTransitionMinutes(v)
        }
    }
}
