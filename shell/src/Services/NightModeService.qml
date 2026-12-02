pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Services
import "../Common/suncalc.js" as SunCalc

Singleton {
    id: root
    readonly property var log: Log.scoped("NightModeService")

    // Night light through hyprsunset (Hyprland's CTM protocol), run by the shell while
    // night light is on and told the temperature with `hyprctl hyprsunset temperature N`.
    // The schedule (set times, or sunset to sunrise from Common/suncalc.js) is worked
    // out here every minute.
    property bool nightModeEnabled: false
    property bool nightModePaused: false
    property bool automationAvailable: gammaControlAvailable
    // hyprsunset installed and a Hyprland session to talk to.
    property bool gammaControlAvailable: false
    property int resumeRecoveryAttempt: 0
    readonly property bool _gammaNeeded: nightModeEnabled

    property var gammaState: ({})
    property int gammaCurrentTemp: 0
    property string gammaNextTransition: ""
    property string gammaSunriseTime: ""
    property string gammaSunsetTime: ""
    property string gammaDawnTime: ""
    property string gammaNightTime: ""
    property bool gammaIsDay: true
    property real gammaSunPosition: 0
    property int gammaLowTemp: SessionData.nightModeTemperature || 4000
    property int gammaHighTemp: Math.max(SessionData.nightModeHighTemperature || 6500, gammaLowTemp)
    // Gamma and contrast curves need wlr-gamma-control, which hyprsunset doesn't do.
    readonly property bool gammaAdjustAvailable: false

    // Where "sunset to sunrise" is: set coordinates, or found from the IP address once.
    property real _ipLatitude: 0
    property real _ipLongitude: 0
    property bool _ipLookupDone: false
    property int _sentTemp: 0

    readonly property bool _wantSunset: gammaControlAvailable && nightModeEnabled && !nightModePaused

    Process {
        id: detectHyprsunset
        running: true
        command: ["sh", "-c", "command -v hyprsunset >/dev/null && [ -n \"$HYPRLAND_INSTANCE_SIGNATURE\" ]"]
        onExited: exitCode => {
            root.gammaControlAvailable = exitCode === 0;
            if (exitCode !== 0)
                root.log.info("Night light unavailable: needs hyprsunset and Hyprland");
            root.evaluateNightMode();
        }
    }

    Process {
        id: sunsetProcess
        running: false
        command: ["hyprsunset", "-t", String(root._startTemp)]
        onExited: exitCode => {
            root._sentTemp = 0;
            if (root._wantSunset)
                sunsetRestart.restart();
        }
    }
    property int _startTemp: 6500

    Timer {
        id: sunsetRestart
        interval: 3000
        onTriggered: root._applyTemperature()
    }

    function _setTemperature(temp) {
        gammaCurrentTemp = temp;
        _applyTemperature();
    }

    function _applyTemperature() {
        if (!_wantSunset) {
            if (sunsetProcess.running) {
                Quickshell.execDetached(["hyprctl", "hyprsunset", "identity"]);
                sunsetProcess.running = false;
            }
            _sentTemp = 0;
            return;
        }
        const temp = gammaCurrentTemp || SessionData.nightModeTemperature || 4000;
        if (!sunsetProcess.running) {
            _startTemp = temp;
            _sentTemp = temp;
            sunsetProcess.running = true;
            return;
        }
        if (temp === _sentTemp)
            return;
        _sentTemp = temp;
        Proc.runCommand("hyprsunset-temperature", ["hyprctl", "hyprsunset", "temperature", String(temp)], (output, exitCode) => {
            if (exitCode !== 0)
                root.log.warn("hyprctl hyprsunset temperature failed:", output.trim());
        }, 50);
    }

    on_WantSunsetChanged: _applyTemperature()

    function _setNightModeEnabled(enabled, quiet, onComplete) {
        if (!gammaControlAvailable) {
            if (!quiet && enabled)
                ToastService.showWarning(I18n.tr("Night light needs hyprsunset", "toast when night light can't start"));
            if (onComplete)
                onComplete(false);
            return;
        }
        ToastService.dismissCategory("night-mode");
        if (onComplete)
            onComplete(true);
        _applyTemperature();
    }

    function enableNightMode() {
        nightModeEnabled = true;
        SessionData.setNightModeEnabled(true);

        _setNightModeEnabled(true, false, success => {
            if (!success) {
                nightModeEnabled = false;
                SessionData.setNightModeEnabled(false);
                return;
            }
            evaluateNightMode();
            root.handleNightModeExceptions();
        });
    }

    function disableNightMode() {
        nightModeEnabled = false;
        nightModePaused = false;
        SessionData.setNightModeEnabled(false);
        _applyTemperature();
    }

    function toggleNightMode() {
        if (nightModeEnabled) {
            disableNightMode();
        } else {
            enableNightMode();
        }
    }

    function pauseNightMode() {
        nightModePaused = true;
    }

    function resumeNightMode() {
        nightModePaused = false;
    }

    function isNightModeExcludedApp(appId: string): bool {
        const excludedApps = SettingsData.nightModeExcludedApps || [];
        if (!excludedApps.length)
            return false;

        const desktopId = DesktopEntries.heuristicLookup(Paths.moddedAppId(appId))?.id ?? "";
        return excludedApps.some(excludedId => Paths.isAppIdMatch(appId, excludedId, desktopId));
    }

    function handleNightModeExceptions() {
        if (!nightModeEnabled)
            return;

        if (CompositorService.inOverview) {
            if (nightModePaused)
                resumeNightMode();
            return;
        }

        const activeApp = ToplevelManager.activeToplevel;
        if (!activeApp) {
            if (nightModePaused && !ToplevelManager.toplevels.values.length)
                resumeNightMode();
            return;
        }

        const shouldPause = (SettingsData.nightModeExcludeFullscreen && activeApp.fullscreen) || isNightModeExcludedApp(activeApp.appId);
        if (shouldPause === nightModePaused)
            return;

        if (shouldPause)
            pauseNightMode();
        else
            resumeNightMode();
    }

    property bool _gammaWarned: false

    function applyGammaAdjustments() {
        if (_gammaWarned || (SessionData.displayGamma === 1.0 && SessionData.displayContrast === 1.0))
            return;
        _gammaWarned = true;
        ToastService.showWarning(I18n.tr("Gamma and contrast aren't available on Archelon Shell yet", "toast when the display gamma slider is used"));
    }

    function setDisplayGamma(gamma) {
        SessionData.setDisplayGamma(gamma);
    }

    function setDisplayContrast(contrast) {
        SessionData.setDisplayContrast(contrast);
    }

    function applyNightModeDirectly() {
        gammaNextTransition = "";
        gammaIsDay = false;
        _setTemperature(SessionData.nightModeTemperature || 4000);
    }

    function startAutomation() {
        const mode = SessionData.nightModeAutoMode || "time";
        if (mode === "location")
            startLocationBasedMode();
        else
            startTimeBasedMode();
    }

    // Temperature at `now` for a night from `nightStart` to `nightEnd` (Dates, the night
    // that contains or follows now), fading over `fadeMin` minutes after each boundary.
    function _scheduleTemp(now, nightStart, nightEnd, fadeMin) {
        const low = gammaLowTemp, high = gammaHighTemp;
        const fade = Math.max(0, fadeMin || 0) * 60000;
        const t = now.getTime();
        const s = nightStart.getTime(), e = nightEnd.getTime();
        if (t >= s && t < e) {
            gammaIsDay = false;
            gammaNextTransition = nightEnd.toISOString();
            if (fade > 0 && t < s + fade)
                return Math.round(high + (low - high) * (t - s) / fade);
            return low;
        }
        gammaIsDay = true;
        gammaNextTransition = nightStart.toISOString();
        // Just after the night ended: still fading back.
        const prevEnd = e - 86400000;
        if (fade > 0 && t >= prevEnd && t < prevEnd + fade)
            return Math.round(low + (high - low) * (t - prevEnd) / fade);
        return high;
    }

    function _atToday(now, h, m) {
        return new Date(now.getFullYear(), now.getMonth(), now.getDate(), h, m, 0);
    }

    function startTimeBasedMode() {
        const now = new Date();
        let start = _atToday(now, SessionData.nightModeStartHour, SessionData.nightModeStartMinute);
        let end = _atToday(now, SessionData.nightModeEndHour, SessionData.nightModeEndMinute);
        if (end <= start)
            end = new Date(end.getTime() + 86400000);
        // The night may have begun yesterday.
        if (now < start && now.getTime() < end.getTime() - 86400000) {
            start = new Date(start.getTime() - 86400000);
            end = new Date(end.getTime() - 86400000);
        } else if (now >= end) {
            start = new Date(start.getTime() + 86400000);
            end = new Date(end.getTime() + 86400000);
        }
        gammaSunsetTime = "";
        gammaSunriseTime = "";
        _setTemperature(_scheduleTemp(now, start, end, SessionData.nightModeTransitionMinutes));
    }

    function _coords() {
        if (SessionData.nightModeUseIPLocation) {
            if (!_ipLookupDone)
                _lookupIpLocation();
            return (_ipLatitude !== 0 || _ipLongitude !== 0) ? [_ipLatitude, _ipLongitude] : null;
        }
        if (SessionData.latitude !== 0.0 || SessionData.longitude !== 0.0)
            return [SessionData.latitude, SessionData.longitude];
        return null;
    }

    function _lookupIpLocation() {
        _ipLookupDone = true;
        Proc.runCommand("night-ip-location", ["curl", "-s", "--max-time", "10", "http://ip-api.com/json/?fields=status,lat,lon,city"], (output, exitCode) => {
            try {
                const r = JSON.parse(output);
                if (r.status === "success") {
                    root._ipLatitude = r.lat;
                    root._ipLongitude = r.lon;
                    if (r.city)
                        SessionData.setNightModeLocationName(r.city);
                    root.evaluateNightMode();
                    return;
                }
            } catch (e) {}
            root.log.warn("Couldn't find the location from the IP address");
            root._ipLookupDone = false;
        }, 0, 15000);
    }

    function startLocationBasedMode() {
        const c = _coords();
        if (!c) {
            log.warn("Location mode selected but no coordinates set and IP location disabled");
            applyNightModeDirectly();
            return;
        }
        const now = new Date();
        const today = SunCalc.getTimes(now, c[0], c[1]);
        const pos = SunCalc.getPosition(now, c[0], c[1]);
        gammaSunPosition = pos.altitude * 180 / Math.PI;
        const valid = d => d instanceof Date && !isNaN(d);
        if (!valid(today.sunrise) || !valid(today.sunset)) {
            // Polar day or night.
            gammaIsDay = pos.altitude > 0;
            gammaSunriseTime = gammaSunsetTime = gammaNextTransition = "";
            _setTemperature(gammaIsDay ? gammaHighTemp : gammaLowTemp);
            return;
        }
        gammaSunriseTime = today.sunrise.toISOString();
        gammaSunsetTime = today.sunset.toISOString();
        gammaDawnTime = valid(today.dawn) ? today.dawn.toISOString() : "";
        gammaNightTime = valid(today.night) ? today.night.toISOString() : "";
        let start, end;
        if (now < today.sunrise) {
            start = SunCalc.getTimes(new Date(now.getTime() - 86400000), c[0], c[1]).sunset;
            end = today.sunrise;
        } else {
            start = today.sunset;
            end = SunCalc.getTimes(new Date(now.getTime() + 86400000), c[0], c[1]).sunrise;
        }
        if (!valid(start) || !valid(end)) {
            _setTemperature(pos.altitude > 0 ? gammaHighTemp : gammaLowTemp);
            return;
        }
        _setTemperature(_scheduleTemp(now, start, end, SessionData.nightModeTransitionMinutes));
    }

    function evaluateNightMode() {
        if (!nightModeEnabled) {
            _applyTemperature();
            return;
        }
        restartTimer.nextAction = SessionData.nightModeAutoEnabled ? "automation" : "direct";
        restartTimer.start();
    }

    function runResumeRecoveryPass() {
        if (nightModeEnabled) {
            _sentTemp = 0;
            evaluateNightMode();
        }
    }

    function checkGammaControlAvailability() {
        detectHyprsunset.running = true;
    }

    Timer {
        // The schedule moves on by itself: re-work it out every minute (fades included).
        interval: 60000
        repeat: true
        running: root.nightModeEnabled && SessionData.nightModeAutoEnabled
        onTriggered: root.startAutomation()
    }

    Timer {
        id: gammaAdjustTimer
        interval: 250
        repeat: false
        onTriggered: applyGammaAdjustments()
    }

    Timer {
        id: restartTimer
        property string nextAction: ""
        interval: 250
        repeat: false

        onTriggered: {
            if (nextAction === "automation") {
                startAutomation();
            } else if (nextAction === "direct") {
                applyNightModeDirectly();
            }
            nextAction = "";
        }
    }

    Timer {
        id: resumeRecoveryTimer
        interval: 400
        repeat: false

        onTriggered: {
            runResumeRecoveryPass();
            resumeRecoveryAttempt++;

            switch (resumeRecoveryAttempt) {
            case 1:
                interval = 1400;
                restart();
                return;
            case 2:
                interval = 2600;
                restart();
                return;
            }

            resumeRecoveryAttempt = 0;
            interval = 400;
        }
    }

    Component.onCompleted: {
        nightModeEnabled = SessionData.nightModeEnabled;
    }

    Connections {
        target: SessionService
        enabled: root._gammaNeeded

        function onSessionResumed() {
            resumeRecoveryAttempt = 0;
            resumeRecoveryTimer.interval = 400;
            resumeRecoveryTimer.restart();
        }
    }

    Connections {
        target: SessionData

        function onNightModeEnabledChanged() {
            nightModeEnabled = SessionData.nightModeEnabled;
            evaluateNightMode();
        }

        function onNightModeAutoEnabledChanged() {
            evaluateNightMode();
        }
        function onNightModeAutoModeChanged() {
            evaluateNightMode();
        }
        function onNightModeStartHourChanged() {
            evaluateNightMode();
        }
        function onNightModeStartMinuteChanged() {
            evaluateNightMode();
        }
        function onNightModeEndHourChanged() {
            evaluateNightMode();
        }
        function onNightModeEndMinuteChanged() {
            evaluateNightMode();
        }
        function onNightModeTransitionMinutesChanged() {
            evaluateNightMode();
        }
        function onNightModeTemperatureChanged() {
            evaluateNightMode();
        }
        function onNightModeHighTemperatureChanged() {
            evaluateNightMode();
        }
        function onLatitudeChanged() {
            evaluateNightMode();
        }
        function onLongitudeChanged() {
            evaluateNightMode();
        }
        function onNightModeUseIPLocationChanged() {
            evaluateNightMode();
        }
        function onDisplayGammaChanged() {
            gammaAdjustTimer.restart();
        }
        function onDisplayContrastChanged() {
            gammaAdjustTimer.restart();
        }
    }

    Connections {
        target: SettingsData

        function onNightModeExcludedAppsChanged() {
            root.handleNightModeExceptions();
        }

        function onNightModeExcludeFullscreenChanged() {
            root.handleNightModeExceptions();
        }
    }

    Connections {
        target: ToplevelManager
        enabled: root.nightModeEnabled
        function onActiveToplevelChanged() {
            root.handleNightModeExceptions();
        }
    }

    Connections {
        target: ToplevelManager.activeToplevel
        enabled: root.nightModeEnabled
        function onFullscreenChanged() {
            root.handleNightModeExceptions();
        }
    }

    Connections {
        target: CompositorService
        enabled: root.nightModeEnabled
        function onInOverviewChanged() {
            root.handleNightModeExceptions();
        }
    }

    IpcHandler {
        function toggle(): string {
            root.toggleNightMode();
            return root.nightModeEnabled ? "Night mode enabled" : "Night mode disabled";
        }

        function enable(): string {
            root.enableNightMode();
            return "Night mode enabled";
        }

        function disable(): string {
            root.disableNightMode();
            return "Night mode disabled";
        }

        function status(): string {
            if (!root.gammaControlAvailable)
                return "Night mode: unavailable (needs hyprsunset on Hyprland)";

            const parts = ["Night mode: " + (root.nightModeEnabled ? "enabled" : "disabled")];

            if (root.gammaCurrentTemp > 0)
                parts.push("Current temperature: " + root.gammaCurrentTemp + "K");

            parts.push("Target night temperature: " + SessionData.nightModeTemperature + "K");

            if (root.gammaAdjustAvailable) {
                parts.push("Gamma: " + SessionData.displayGamma);
                parts.push("Contrast: " + SessionData.displayContrast);
            }

            if (SessionData.nightModeAutoEnabled) {
                parts.push("Target day temperature: " + SessionData.nightModeHighTemperature + "K");
                parts.push("Automation: " + SessionData.nightModeAutoMode);
                parts.push("Period: " + (root.gammaIsDay ? "day" : "night"));

                if (root.gammaNextTransition)
                    parts.push("Next transition: " + root.gammaNextTransition);
                if (root.gammaSunriseTime)
                    parts.push("Sunrise: " + root.gammaSunriseTime);
                if (root.gammaSunsetTime)
                    parts.push("Sunset: " + root.gammaSunsetTime);
            }

            return parts.join("\n");
        }

        function gamma(value: string): string {
            if (!root.gammaAdjustAvailable)
                return "Gamma adjustment isn't available (hyprsunset has no gamma curve)";
            if (!value)
                return SessionData.displayGamma.toString();

            const gamma = parseFloat(value);
            if (isNaN(gamma) || gamma < 0.5 || gamma > 2.0)
                return "Gamma must be between 0.5 and 2.0";

            root.setDisplayGamma(gamma);
            return "Gamma set to " + gamma;
        }

        function contrast(value: string): string {
            if (!root.gammaAdjustAvailable)
                return "Contrast adjustment isn't available (hyprsunset has no contrast)";
            if (!value)
                return SessionData.displayContrast.toString();

            const contrast = parseFloat(value);
            if (isNaN(contrast) || contrast < 0.5 || contrast > 2.0)
                return "Contrast must be between 0.5 and 2.0";

            root.setDisplayContrast(contrast);
            return "Contrast set to " + contrast;
        }

        function getCurrentTemp(): string {
            if (!root.gammaControlAvailable)
                return "Gamma control not available";
            if (root.gammaCurrentTemp <= 0)
                return "No current temperature reported";
            return root.gammaCurrentTemp.toString();
        }

        function getTargetTemp(): string {
            return SessionData.nightModeTemperature.toString();
        }

        function getDayTemp(): string {
            return SessionData.nightModeHighTemperature.toString();
        }

        function setTargetTemp(value: string): string {
            if (!value)
                return "Usage: night setTargetTemp <1000-6000>";

            const temp = parseInt(value);
            if (isNaN(temp))
                return "Invalid temperature: " + value;
            if (temp < 1000 || temp > 6000)
                return "Temperature must be between 1000K and 6000K";

            const rounded = Math.round(temp / 500) * 500;
            if (rounded > SessionData.nightModeHighTemperature)
                return "Night temperature must not exceed the day temperature (" + SessionData.nightModeHighTemperature + "K)";
            SessionData.setNightModeTemperature(rounded);

            if (root.nightModeEnabled) {
                switch (true) {
                case SessionData.nightModeAutoEnabled:
                    root.startAutomation();
                    break;
                default:
                    root.applyNightModeDirectly();
                    break;
                }
            }

            if (rounded !== temp)
                return "Night temperature set to " + rounded + "K (rounded from " + temp + "K)";
            return "Night temperature set to " + rounded + "K";
        }

        function setDayTemp(value: string): string {
            if (!value)
                return "Usage: night setDayTemp <1000-6500>";

            const temp = parseInt(value);
            if (isNaN(temp))
                return "Invalid temperature: " + value;
            if (temp < 1000 || temp > 6500)
                return "Temperature must be between 1000K and 6500K";

            const rounded = Math.round(temp / 500) * 500;
            if (rounded < SessionData.nightModeTemperature)
                return "Day temperature must be at least the night temperature (" + SessionData.nightModeTemperature + "K)";
            SessionData.setNightModeHighTemperature(rounded);

            if (root.nightModeEnabled && SessionData.nightModeAutoEnabled)
                root.startAutomation();

            if (rounded !== temp)
                return "Day temperature set to " + rounded + "K (rounded from " + temp + "K)";
            return "Day temperature set to " + rounded + "K";
        }

        function getSchedule(): string {
            if (!SessionData.nightModeAutoEnabled)
                return "Automation disabled";

            const parts = ["Mode: " + SessionData.nightModeAutoMode];
            parts.push("Period: " + (root.gammaIsDay ? "day" : "night"));

            if (root.gammaDawnTime)
                parts.push("Dawn: " + root.gammaDawnTime);
            if (root.gammaSunriseTime)
                parts.push("Sunrise: " + root.gammaSunriseTime);
            if (root.gammaSunsetTime)
                parts.push("Sunset: " + root.gammaSunsetTime);
            if (root.gammaNightTime)
                parts.push("Night: " + root.gammaNightTime);
            if (root.gammaNextTransition)
                parts.push("Next transition: " + root.gammaNextTransition);
            if (root.gammaSunPosition > 0)
                parts.push("Sun position: " + root.gammaSunPosition.toFixed(2) + "°");

            return parts.join("\n");
        }

        target: "night"
    }
}
