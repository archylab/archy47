.pragma library
// Archelon Bar: the thinking, with no QML in it (tests/bar.mjs runs it in Node). Which
// widgets a bar config asks for, where the bar sits, how big it is, what the shared layout
// (Common/ShellLayout.qml) should be told about it, and the few small rules the widgets share.

// Every widget id the bar draws, and the file in Widgets/ that draws it. The ids are the
// old DMS ones, so existing bar configs keep working; anything else is skipped.
var WIDGETS = {
    launcherButton: "Launcher",
    workspaceSwitcher: "Workspaces",
    focusedWindow: "WindowTitle",
    clock: "Clock",
    archelonIsland: "Island",
    desktopMode: "DesktopMode",
    weather: "Weather",
    music: "Media",
    systemTray: "Tray",
    clipboard: "Clipboard",
    archelonAgents: "Agents",
    cpuUsage: "Cpu",
    cpuTemp: "CpuTemp",
    memUsage: "Memory",
    diskUsage: "Disk",
    network_speed_monitor: "NetSpeed",
    notificationButton: "Notifications",
    battery: "Battery",
    controlCenterButton: "ControlCenter",
    network: "Network",
    vpn: "Vpn",
    bluetooth: "Bluetooth",
    volume: "Volume",
    idleInhibitor: "IdleInhibitor",
    keyboard_layout_name: "KeyboardLayout",
    capsLockIndicator: "CapsLock",
    privacyIndicator: "Privacy",
    powerMenuButton: "PowerMenu",
    systemUpdate: "SystemUpdate",
    notepadButton: "Notepad",
    colorPicker: "ColorPicker",
    spacer: "Spacer",
    separator: "Separator"
};

// A plugin's widget ("plugin:<plugin>:<widget>", from its [[widget]] with where = "bar"),
// drawn by Widgets/Plugin.qml from what the plugin's Lua returns (Services/plugins.js).
var PLUGIN_WIDGET = /^plugin:[a-z][a-z0-9-]{1,39}:[a-z][a-z0-9_-]{0,39}$/;

function supported(id) {
    return Object.prototype.hasOwnProperty.call(WIDGETS, id) || PLUGIN_WIDGET.test(String(id));
}

function widgetFile(id) {
    if (!supported(id))
        return "";
    return "Widgets/" + (PLUGIN_WIDGET.test(String(id)) ? "Plugin" : WIDGETS[id]) + ".qml";
}

// A section's list ("clock" or {id, enabled, ...options}) as the widgets to draw:
// [{id, key, section, options}]. Hidden entries (enabled: false) and unknown ids drop out
// quietly. The key ("clock#1", the first clock) names the widget for IPC and popouts.
function entries(list, section) {
    const out = [];
    const seen = {};
    (Array.isArray(list) ? list : []).forEach(raw => {
        const id = typeof raw === "string" ? raw : (raw && (raw.id || raw.widgetId)) || "";
        if (!supported(id) || (raw && raw.enabled === false))
            return;
        seen[id] = (seen[id] || 0) + 1;
        out.push({
            id: id,
            key: id + "#" + seen[id],
            section: section || "left",
            options: typeof raw === "string" ? { id: id } : raw
        });
    });
    return out;
}

// Island and dot configs belong to the Island, not to this bar.
function isBar(config) {
    return !!config && config.island !== true && config.dot !== true;
}

// The bar only does top and bottom; a Left or Right config shows on top until vertical bars exist.
function position(config) {
    return config && config.position === 1 ? 1 : 0;
}

function edge(config) {
    return position(config) === 1 ? "bottom" : "top";
}

// Sizes at the bar's font scale: 32 px tall, 13 px text, 18 px icons at 1.
function metrics(fontScale) {
    const s = scaleOf(fontScale);
    const height = Math.round(36 * s);
    const pill = Math.round(28 * s);
    return {
        height: height,
        text: Math.round(13 * s),
        icon: Math.round(17 * s),
        slot: Math.round(30 * s),   // every icon's own width: icons sit evenly apart
        pill: pill,                 // the rounded island each row floats in
        inset: Math.round((height - pill) / 2),
        gap: 8,      // between widgets
        pad: 10,     // inside a text widget
        end: 8       // between an island and the screen's edge
    };
}

function scaleOf(fontScale) {
    const s = Number(fontScale);
    return isFinite(s) && s > 0 ? Math.max(0.5, Math.min(2, s)) : 1;
}

// The thickness on a screen with this scale, on whole device pixels (an even count, so
// centred things stay sharp).
function thickness(fontScale, dpr) {
    const d = dpr || 1;
    return 2 * Math.round(metrics(fontScale).height * d / 2) / d;
}

// What the shared layout (LayoutResolver, via ShellLayout) is told about a bar: the same
// config with everything this bar ignores set the way it draws. Flush with the edge, no
// gaps or curved corners, top or bottom, never on the overlay layer or flattened. Island
// and dot configs pass through untouched.
function layoutConfig(config) {
    if (!isBar(config))
        return config;
    return Object.assign({}, config, {
        position: position(config),
        attachToScreenEdge: true,
        spacing: 0,
        bottomGap: 0,
        gothCornersEnabled: false,
        barLengthMode: "full",
        barLengthPadding: 0,
        useOverlayLayer: false,
        maximizeDetection: false,
        hideOnLastDisplay: false,
        popupGapsAuto: true,
        openOnOverview: false,
        showOnWindowsOpen: false,
        hideOnFullscreen: false
    });
}

// Whether the bar is shown right now. Hidden (visible: false) wins; auto-hide shows it while
// the pointer is on it, one of its popouts is open, or IPC asked (bar toggleReveal).
function revealed(state) {
    if (state.visible === false)
        return false;
    if (!state.autoHide)
        return true;
    return !!(state.hovered || state.popoutOpen || state.ipcReveal);
}

// The focused window's title without the app's name on the end ("notes.md - Zed" -> "notes.md").
// Compact shows just that; with no title, the app's name.
function windowTitle(title, appName, compact) {
    const t = String(title || "");
    const app = String(appName || "");
    if (!t || t === app)
        return t || (compact ? app : "");
    if (app && t.endsWith(app)) {
        const trimmed = t.slice(0, t.length - app.length).replace(/\s*[-—–|]\s*$/, "");
        return trimmed || app;
    }
    return t;
}

// Bytes per second, short: "0 B", "512 B", "1.2 K", "34 K", "5.6 M".
function rate(bytes) {
    const b = Math.max(0, Number(bytes) || 0);
    if (b < 1024)
        return Math.round(b) + " B";
    const units = ["K", "M", "G"];
    let v = b / 1024;
    let i = 0;
    while (v >= 1024 && i < units.length - 1) {
        v /= 1024;
        i++;
    }
    return (v < 10 ? v.toFixed(1) : Math.round(v)) + " " + units[i];
}

// A volume step from a wheel event's angle: 5 % a notch, touchpads summed to a notch first.
// Returns [step, carry] so the caller keeps the leftover for the next event.
function wheelStep(delta, carry) {
    const mouse = Math.abs(delta) >= 120 && Math.abs(delta) % 120 === 0;
    if (mouse)
        return [delta > 0 ? 5 : -5, 0];
    const sum = (carry || 0) + delta;
    if (Math.abs(sum) < 120)
        return [0, sum];
    return [sum > 0 ? 1 : -1, 0];
}

// The colour role for a level against warn and danger thresholds: "", "warn" or "danger".
function level(value, warn, danger) {
    if (!(value > warn))
        return "";
    return value > danger ? "danger" : "warn";
}

// The network's icon: Ethernet, mobile data or the Wi-Fi signal (a VPN on top shows what
// it runs over). state: {toggling, status, ethernet, cellular, wifiIcon}.
function networkIcon(state) {
    if (state.toggling)
        return "sync";
    switch (state.status) {
    case "ethernet":
        return "lan";
    case "cellular":
        return "network_cell";
    case "vpn":
        return state.ethernet ? "lan" : state.cellular ? "network_cell" : (state.wifiIcon || "wifi");
    default:
        return state.wifiIcon || "wifi_off";
    }
}

// A workspace's label: "" (just a mark), its number, its name, or "2: web". opts:
// {showIndex, showName, superNumbers, ids}. While Super is held (superNumbers) the number
// is its place among the workspaces (ids), what Super + that number goes to.
function workspaceLabel(ws, opts) {
    if (!ws)
        return "";
    let number = ws.idx ?? ws.id ?? ws.name ?? "";
    if (opts.superNumbers && ws.id > 0) {
        const place = (opts.ids || []).filter(id => id > 0).slice().sort((a, b) => a - b).indexOf(ws.id);
        if (place >= 0)
            number = place + 1;
    }
    const showIndex = opts.showIndex || opts.superNumbers;
    const name = opts.showName && ws.name && String(ws.name) !== String(ws.id) ? String(ws.name) : "";
    if (name)
        return showIndex ? number + ": " + name : name;
    return showIndex ? String(number) : "";
}
