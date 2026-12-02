// Archelon plugins in the shell. Runs `archelon-plugin serve` once (restarted if it dies)
// and holds what it streams: what each plugin widget shows, what each search provider
// found. Reads index.json (what the enabled plugins add, written by archelon-plugin) and
// registers plugin widgets for the desktop and the lock screen. Tells serve what happens
// (lock, idle, the battery, the network, the workspace, notifications, the wallpaper) so
// plugins' hooks run and their widgets refresh. The bar (Widgets/Plugin.qml), the control
// centre, desktop and lock widgets (ArchelonPluginWidget.qml), Beacon, Settings and the
// OSD read it; the thinking is in plugins.js. Protocol: the top of archelon-plugin's serve.
//
// IPC (archelon-plugin uses it for one-off runs): archelonPlugins osd <icon> <text> <level>
// | refresh <plugin> | event <name> <args json> | reload | state.
pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.Common
import "plugins.js" as P

Singleton {
    id: root

    readonly property var log: Log.scoped("ArchelonPluginHost")
    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/archelon/plugins"

    property var index: null                                   // index.json
    readonly property var widgets: (index && index.widgets) || []       // enabled plugins' widget definitions
    readonly property var providers: (index && index.providers) || []   // and search providers
    property var data: ({})        // widget key -> what its update last returned
    property var errors: ({})      // widget key -> why its update failed
    property var results: ({})     // provider key -> {query, results}
    property bool serving: false
    // Events wait until the session has settled (the first values aren't changes).
    property bool settled: false

    signal osd(string icon, string text, real level)

    function widgetDef(key) {
        return P.defOf(widgets, key);
    }
    function widgetsAt(where) {
        return P.widgetsAt(widgets, where);
    }
    function face(key) {
        return P.face(widgetDef(key), data[key], errors[key]);
    }

    function send(msg) {
        if (serving && serve.running)
            serve.write(JSON.stringify(msg) + "\n");
    }
    // row: which of the widget's rows was clicked (its link opens), when one was.
    function click(key, button, row) {
        const msg = { op: "click", widget: key, button: button || "left" };
        if (row !== undefined && row >= 0)
            msg.row = row;
        send(msg);
    }
    function query(text) {
        send({ op: "query", text: String(text || "") });
    }
    function activate(plugin, action, args) {
        send({ op: "activate", plugin: plugin, action: action, args: args || [] });
    }
    function emit(event, args) {
        if (settled)
            send({ op: "event", event: event, args: (args || []).map(a => String(a)), hooks: true });
    }

    // ---- what the enabled plugins add ------------------------------------------------------
    FileView {
        id: indexFile
        path: root.stateDir + "/index.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.index = JSON.parse(text());
            } catch (e) {
                root.index = null;
            }
            root.registerDesktopWidgets();
            root.send({ op: "reload" });
        }
        onLoadFailed: root.index = null
    }

    // Plugin widgets for the desktop and the lock screen, as widget kinds Settings offers.
    property var registered: []
    function registerDesktopWidgets() {
        const now = [];
        for (const d of widgets) {
            const desk = d.where.includes("desktop"), lock = d.where.includes("lock");
            if (!desk && !lock)
                continue;
            now.push(d.key);
            DesktopWidgetRegistry.registerWidget({
                id: d.key,
                name: d.title,
                icon: d.icon || "extension",
                description: "From the " + d.pluginName + " plugin",
                type: "archelon-plugin",
                lockOnly: !desk,
                lock: lock,
                defaultConfig: { transparency: 0.8 },
                defaultSize: { width: 260, height: 150 }
            });
        }
        for (const key of registered)
            if (!now.includes(key))
                DesktopWidgetRegistry.unregisterWidget(key);
        registered = now;
    }

    // ---- archelon-plugin serve ---------------------------------------------------------------
    property int failures: 0
    Process {
        id: serve
        command: ["archelon-plugin", "serve"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => root.handle(line)
        }
        onRunningChanged: root.serving = running
        onExited: code => {
            root.serving = false;
            // Back again soon; slower each time it keeps dying (up to a minute).
            root.failures++;
            restart.interval = Math.min(60000, 2000 * Math.pow(2, Math.min(5, root.failures - 1)));
            restart.restart();
            if (root.failures === 3)
                root.log.warn("archelon-plugin serve keeps stopping (exit " + code + "); see archelon-plugin log");
        }
    }
    Timer {
        id: restart
        onTriggered: serve.running = true
    }
    // Running a while counts as working again.
    Timer {
        running: root.serving
        interval: 60000
        onTriggered: root.failures = 0
    }
    Timer {
        running: true
        interval: 1500
        onTriggered: serve.running = true
    }
    Timer {
        running: true
        interval: 8000
        onTriggered: root.settled = true
    }

    function handle(line) {
        let m;
        try {
            m = JSON.parse(line);
        } catch (e) {
            return;
        }
        switch (m.type) {
        case "widget": {
            const d = Object.assign({}, data);
            const e = Object.assign({}, errors);
            if (m.error) {
                e[m.key] = m.error;
            } else {
                d[m.key] = m.data || {};
                delete e[m.key];
            }
            data = d;
            errors = e;
            break;
        }
        case "results": {
            const r = Object.assign({}, results);
            r[m.key] = { query: m.query, results: m.results || [] };
            results = r;
            break;
        }
        case "osd":
            root.osd(m.icon || "extension", m.text || "", typeof m.level === "number" ? m.level : -1);
            break;
        }
    }

    IpcHandler {
        target: "archelonPlugins"
        function osd(icon: string, text: string, level: string): void {
            const l = Number(level);
            root.osd(icon, text, isFinite(l) && l >= 0 ? Math.min(1, l) : -1);
        }
        function refresh(plugin: string): void {
            root.send(plugin ? { op: "refresh", plugin: plugin } : { op: "refresh" });
        }
        function event(name: string, args: string): void {
            let a = [];
            try {
                a = JSON.parse(args || "[]");
            } catch (e) {}
            // Its hooks have run already (archelon-plugin emit): only the widgets listening.
            root.send({ op: "event", event: name, args: Array.isArray(a) ? a.map(x => String(x)) : [], hooks: false });
        }
        function reload(): void {
            indexFile.reload();
        }
        function state(): string {
            return JSON.stringify({ serving: root.serving, widgets: root.widgets.map(w => w.key), data: root.data, errors: root.errors });
        }
    }

    // ---- what happens, for hooks and widgets' events ------------------------------------------
    readonly property bool locked: IdleService.isShellLocked
    onLockedChanged: emit(locked ? "lock" : "unlock")

    Connections {
        target: SessionService
        function onSessionResumed() {
            root.emit("resume");
        }
    }

    IdleMonitor {
        timeout: 300
        respectInhibitors: true
        onIsIdleChanged: root.emit(isIdle ? "idle" : "active")
    }

    readonly property bool lowBattery: BatteryService.isLowBattery
    onLowBatteryChanged: if (lowBattery) emit("battery-low", [Math.round(BatteryService.batteryLevel)])
    readonly property bool pluggedIn: BatteryService.batteryAvailable && BatteryService.isPluggedIn
    onPluggedInChanged: if (BatteryService.batteryAvailable) emit("power-changed", [pluggedIn ? "ac" : "battery"])

    readonly property string networkStatus: NetworkService.networkStatus || ""
    onNetworkStatusChanged: emit("network-changed", [networkStatus])

    readonly property string workspace: CompositorService.isHyprland ? (Hyprland.focusedWorkspace?.name ?? "") : ""
    onWorkspaceChanged: if (workspace) emit("workspace-changed", [workspace])

    readonly property string wallpaper: SessionData.wallpaperPath || ""
    onWallpaperChanged: if (wallpaper) emit("wallpaper-set", [wallpaper])

    Connections {
        target: NotificationService
        // Only the app and the summary, and only to plugins with the "notifications" permission.
        function onArchelonNotified(appName, summary) {
            root.emit("notification", [appName, summary]);
        }
    }
}
