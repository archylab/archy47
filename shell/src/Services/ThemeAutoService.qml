pragma Singleton
pragma ComponentBehavior: Bound

// Automatic light/dark mode (SessionData.themeModeAuto*): light by day, dark by night,
// either on a schedule ("time": the theme's own hours, or Night Light's when
// themeModeShareGammaSettings) or by the sun at SessionData.latitude/longitude
// ("location", Common/suncalc.js). Worked out here every minute and on unlock/resume;
// the dms daemon's theme.auto service used to do it.
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "../Common/suncalc.js" as SunCalc

Singleton {
    id: root
    readonly property var log: Log.scoped("ThemeAutoService")

    property bool active: false
    property bool _warnedNoLocation: false

    Component.onCompleted: {
        if (typeof SessionData !== "undefined" && SessionData.themeModeAutoEnabled)
            start();
    }

    Connections {
        target: SessionData

        function onThemeModeAutoEnabledChanged() {
            if (SessionData.themeModeAutoEnabled)
                root.start();
            else
                root.stop();
        }
    }

    Connections {
        target: SessionData
        enabled: root.active

        function onThemeModeAutoModeChanged() { root.evaluate(); }
        function onThemeModeShareGammaSettingsChanged() { root.evaluate(); }
        function onThemeModeStartHourChanged() { root.evaluate(); }
        function onThemeModeStartMinuteChanged() { root.evaluate(); }
        function onThemeModeEndHourChanged() { root.evaluate(); }
        function onThemeModeEndMinuteChanged() { root.evaluate(); }
        function onNightModeStartHourChanged() { root.evaluate(); }
        function onNightModeStartMinuteChanged() { root.evaluate(); }
        function onNightModeEndHourChanged() { root.evaluate(); }
        function onNightModeEndMinuteChanged() { root.evaluate(); }
        function onLatitudeChanged() { root.evaluate(); }
        function onLongitudeChanged() { root.evaluate(); }
        function onNightModeUseIPLocationChanged() { root.evaluate(); }
    }

    Connections {
        target: SessionService
        enabled: root.active

        function onSessionUnlocked() { root.evaluate(); }
        function onSessionResumed() { root.evaluate(); }
    }

    // A minute is as fine as the schedule gets; it also catches a clock change or a resume.
    Timer {
        interval: 60000
        repeat: true
        running: root.active
        onTriggered: root.evaluate()
    }

    function refresh() {
        evaluate();
    }

    function start() {
        active = true;
        _warnedNoLocation = false;
        evaluate();
    }

    function stop() {
        active = false;
        if (typeof SessionData !== "undefined")
            SessionData.themeModeNextTransition = "";
    }

    function _apply(shouldBeLight, next) {
        if (typeof SessionData !== "undefined")
            SessionData.themeModeNextTransition = next ? next.toISOString() : "";
        if (Theme.isLightMode !== shouldBeLight)
            Theme.setLightMode(shouldBeLight, true, true);
    }

    function evaluate() {
        if (typeof SessionData === "undefined" || !SessionData.themeModeAutoEnabled)
            return;
        if (SessionData.themeModeAutoMode === "location")
            evaluateLocation();
        else
            evaluateTime();
    }

    function evaluateTime() {
        const share = SessionData.themeModeShareGammaSettings;
        // start..end is the dark (night) stretch.
        const startMinutes = (share ? SessionData.nightModeStartHour : SessionData.themeModeStartHour) * 60 + (share ? SessionData.nightModeStartMinute : SessionData.themeModeStartMinute);
        const endMinutes = (share ? SessionData.nightModeEndHour : SessionData.themeModeEndHour) * 60 + (share ? SessionData.nightModeEndMinute : SessionData.themeModeEndMinute);
        const now = new Date();
        const current = now.getHours() * 60 + now.getMinutes();
        const light = startMinutes < endMinutes ? (current < startMinutes || current >= endMinutes) : (current >= endMinutes && current < startMinutes);

        const target = light ? startMinutes : endMinutes;
        const next = new Date(now.getFullYear(), now.getMonth(), now.getDate(), Math.floor(target / 60), target % 60, 0);
        if (next <= now)
            next.setDate(next.getDate() + 1);
        _apply(light, next);
    }

    function evaluateLocation() {
        const lat = SessionData.latitude, lng = SessionData.longitude;
        if (lat === 0.0 && lng === 0.0) {
            if (!_warnedNoLocation)
                log.warn("Automatic light/dark by location needs coordinates (SessionData latitude/longitude); nothing changed");
            _warnedNoLocation = true;
            return;
        }
        const now = new Date();
        const today = SunCalc.getTimes(now, lat, lng);
        const rise = today.sunrise, set = today.sunset;
        // Polar day or night: no sunrise or sunset today.
        if (!(rise instanceof Date) || isNaN(rise) || !(set instanceof Date) || isNaN(set)) {
            const pos = SunCalc.getPosition(now, lat, lng);
            _apply(pos.altitude > 0, null);
            return;
        }
        const light = now >= rise && now < set;
        let next;
        if (light) {
            next = set;
        } else if (now < rise) {
            next = rise;
        } else {
            const tomorrow = new Date(now.getTime() + 86400000);
            next = SunCalc.getTimes(tomorrow, lat, lng).sunrise;
        }
        _apply(light, next instanceof Date && !isNaN(next) ? next : null);
    }
}
