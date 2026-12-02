pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Services
import "../Common/Wellbeing.js" as Wellbeing

Singleton {
    id: root

    readonly property int idleTimeoutSeconds: 300
    readonly property int summaryDays: Wellbeing.retentionDays
    readonly property var ownAppIds: ["archelon.shell", "dev.duxlabs.shell", "com.danklinux.dms", "org.quickshell", "quickshell"]
    // Screen time is counted here (it was the dms daemon's wellbeing service): every
    // tick while you're active, the focused app and the day get the seconds, kept per day
    // in a JSON file in the shell's state folder (retentionDays of them).
    readonly property bool available: true
    readonly property bool enabled: SettingsData.wellbeingEnabled
    readonly property bool tracking: available && enabled
    readonly property bool sessionActive: !idleMonitor.isIdle && !IdleService.isShellLocked && !SessionService.locked
    readonly property var limitParams: {
        const apps = {};
        const stored = SettingsData.wellbeingAppLimits ?? {};
        for (const appId in stored) {
            const minutes = Number(stored[appId]);
            if (minutes > 0)
                apps[appId] = minutes * 60;
        }
        return {
            "daily": Math.max(0, Number(SettingsData.wellbeingDailyLimit) || 0) * 60,
            "apps": apps
        };
    }
    readonly property Toplevel managerActiveToplevel: ToplevelManager.activeToplevel

    property string focusedAppId: ""
    property var today: Wellbeing.emptyDay("")
    property int revision: 0
    // Every day kept, oldest first: { date, active, apps: { appId: seconds } }.
    property var days: []
    property bool _loaded: false
    property bool _dirty: false
    property real _lastTick: 0
    // Limits already announced today: "daily", "app:<id>".
    property var _notified: ({})
    property string _notifiedDate: ""

    readonly property string stateFile: Paths.strip(Paths.state) + "/wellbeing.json"

    IdleMonitor {
        id: idleMonitor
        timeout: root.idleTimeoutSeconds
        respectInhibitors: true
        enabled: root.tracking
    }

    onManagerActiveToplevelChanged: {
        if (!tracking)
            return;
        updateFocusedApp();
    }
    onTrackingChanged: {
        _lastTick = 0;
        if (tracking)
            updateFocusedApp();
    }
    onSessionActiveChanged: {
        tick();
        _wasActive = sessionActive;
    }
    onFocusedAppIdChanged: {
        tick();
        _wasApp = focusedAppId;
    }

    Component.onCompleted: updateFocusedApp()

    Connections {
        target: CompositorService
        enabled: root.tracking

        function onToplevelsChanged() {
            root.updateFocusedApp();
        }

        function onWorkspaceStateChanged() {
            root.updateFocusedApp();
        }
    }

    FileView {
        id: store
        path: root.stateFile
        printErrors: false
        atomicWrites: true
        blockLoading: true
        onLoaded: root._load(text())
        onLoadFailed: root._load("")
    }

    function _load(text) {
        let data = null;
        try {
            data = text ? JSON.parse(text) : null;
        } catch (e) {
            data = null;
        }
        days = Array.isArray(data?.days) ? data.days.filter(d => d && typeof d.date === "string") : [];
        _loaded = true;
        _refreshToday();
    }

    function _refreshToday() {
        const key = Wellbeing.dateKey(new Date());
        today = days.find(d => d.date === key) ?? Wellbeing.emptyDay(key);
        revision++;
    }

    // Adds the seconds since the last tick to the app that had them (the state before a change).
    function tick() {
        const now = Date.now();
        const last = _lastTick;
        _lastTick = now;
        if (!tracking || !_loaded || last === 0)
            return;
        const seconds = Math.min(120, (now - last) / 1000);
        if (seconds <= 0 || !_wasActive)
            return;
        const key = Wellbeing.dateKey(new Date(now));
        let day = days.find(d => d.date === key);
        if (!day) {
            day = Wellbeing.emptyDay(key);
            const cutoff = Wellbeing.dateKey(new Date(now - Wellbeing.retentionDays * 86400000));
            days = days.filter(d => d.date > cutoff).concat([day]);
        }
        day.active = (day.active || 0) + seconds;
        if (_wasApp)
            day.apps[_wasApp] = (day.apps[_wasApp] || 0) + seconds;
        _dirty = true;
        today = day;
        revision++;
        _checkLimits(day);
    }

    // What the time since the last tick belongs to.
    property bool _wasActive: false
    property string _wasApp: ""

    Timer {
        interval: 15000
        repeat: true
        running: root.tracking
        triggeredOnStart: true
        onTriggered: {
            root.tick();
            root._wasActive = root.sessionActive;
            root._wasApp = root.focusedAppId;
        }
    }

    Timer {
        interval: 60000
        repeat: true
        running: root._dirty
        onTriggered: root.save()
    }

    function save() {
        if (!_dirty)
            return;
        _dirty = false;
        store.setText(JSON.stringify({
            "days": days
        }));
    }

    function _checkLimits(day) {
        if (_notifiedDate !== day.date) {
            _notifiedDate = day.date;
            _notified = {};
        }
        const limits = limitParams;
        if (limits.daily > 0 && day.active >= limits.daily && !_notified["daily"]) {
            _notified["daily"] = true;
            notifyLimit({
                "kind": "daily",
                "used": day.active
            });
        }
        for (const appId in limits.apps) {
            const used = day.apps[appId] || 0;
            if (used >= limits.apps[appId] && !_notified["app:" + appId]) {
                _notified["app:" + appId] = true;
                notifyLimit({
                    "kind": "app",
                    "appId": appId,
                    "used": used
                });
            }
        }
    }

    function updateFocusedApp() {
        const window = CompositorService.activeWindowForScreen(null, null, false);
        const appId = window?.appId ?? "";
        focusedAppId = ownAppIds.includes(appId) ? "" : appId;
    }

    function notifyLimit(limit) {
        const summary = limit.kind === "daily" ? I18n.tr("Daily screen time limit reached", "screen time notification title") : I18n.tr("%1 limit reached", "screen time notification title, %1 is an app name").arg(appName(limit.appId));
        ToastService.showWarning(summary, formatDuration(limit.used) + " · " + I18n.tr("Today"));
    }

    function summary(callback) {
        if (!_loaded) {
            callback([]);
            return;
        }
        callback(days.slice(-summaryDays));
    }

    function clearHistory() {
        days = [];
        _dirty = true;
        save();
        _refreshToday();
    }

    function appLimitMinutes(appId) {
        return Math.max(0, Number((SettingsData.wellbeingAppLimits ?? {})[appId]) || 0);
    }

    function setAppLimit(appId, minutes) {
        if (!appId)
            return;
        const limits = Object.assign({}, SettingsData.wellbeingAppLimits ?? {});
        if (minutes > 0)
            limits[appId] = minutes;
        else
            delete limits[appId];
        SettingsData.set("wellbeingAppLimits", limits);
    }

    function desktopEntry(appId) {
        return appId ? DesktopEntries.heuristicLookup(Paths.moddedAppId(appId)) : null;
    }

    function appName(appId) {
        return Paths.getAppName(appId, desktopEntry(appId));
    }

    function formatDuration(seconds) {
        const split = Wellbeing.splitDuration(seconds);
        if (split.hours === 0)
            return I18n.tr("%1m").arg(split.minutes);
        return I18n.tr("%1h %2m").arg(split.hours).arg(split.minutes);
    }

    function parseMinutes(value) {
        const minutes = Number(value);
        return Number.isInteger(minutes) && minutes >= 0 ? minutes : -1;
    }

    function formatLimit(minutes) {
        return minutes > 0 ? formatDuration(minutes * 60) : "none";
    }

    IpcHandler {
        function enable(): string {
            SettingsData.set("wellbeingEnabled", true);
            return "Screen time tracking enabled";
        }

        function disable(): string {
            SettingsData.set("wellbeingEnabled", false);
            return "Screen time tracking disabled";
        }

        function toggle(): string {
            return SettingsData.wellbeingEnabled ? disable() : enable();
        }

        function status(): string {
            const lines = ["Screen time tracking: " + (root.enabled ? "enabled" : "disabled")];
            if (root.tracking)
                lines.push("Today: " + root.formatDuration(root.today.active ?? 0));
            lines.push("Daily limit: " + root.formatLimit(SettingsData.wellbeingDailyLimit));
            return lines.join("\n");
        }

        function today(): string {
            return String(root.tracking ? root.today.active ?? 0 : 0);
        }

        function dailyLimit(minutes: string): string {
            if (minutes === "")
                return root.formatLimit(SettingsData.wellbeingDailyLimit);
            const parsed = root.parseMinutes(minutes);
            if (parsed < 0)
                return "Invalid limit. Use whole minutes, 0 to clear.";
            SettingsData.set("wellbeingDailyLimit", parsed);
            return "Daily limit: " + root.formatLimit(parsed);
        }

        function appLimit(appId: string, minutes: string): string {
            if (!appId)
                return "Missing app id";
            if (minutes === "")
                return root.formatLimit(root.appLimitMinutes(appId));
            const parsed = root.parseMinutes(minutes);
            if (parsed < 0)
                return "Invalid limit. Use whole minutes, 0 to clear.";
            root.setAppLimit(appId, parsed);
            return root.appName(appId) + " limit: " + root.formatLimit(parsed);
        }

        target: "wellbeing"
    }
}
