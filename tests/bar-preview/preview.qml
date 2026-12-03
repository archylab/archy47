// Renders Archelon Bar's view to PNGs, offscreen, with made-up widgets:
//   tests/bar-preview/run.sh -> tests/bar-preview/out/*.png
// The strip, the three rows and the widget faces are the shell's own files; only the
// values in them (and the wallpaper behind) are made up here.
import QtQuick
import QtQuick.Window
import "../../shell/src/Modules/ArchelonBar"
import "../../shell/src/Modules/ArchelonBar/bar.js" as Bar
import "../../shell/src/Common/settings/SettingsSpec.js" as SettingsSpec

Window {
    id: win
    width: 1600
    height: stage.height + 2 * (zoomHeight + 8)
    readonly property int zoomHeight: stage.height * 2
    visible: true
    color: "#000000"

    FontLoader { id: icons; source: "file://" + Qt.application.arguments[Qt.application.arguments.length - 1] }

    // matugen's crimson scheme (Common/ArchelonColors.js), as Theme hands it out.
    readonly property var palettes: ({
        dark: { surface: "#271d1e", text: "#f0dede", quiet: "#d7c1c2", accent: "#ffb3b6", warn: "#ffb870", danger: "#ffb4ab", wall: ["#3a1a20", "#120b0c"] },
        light: { surface: "#fceae9", text: "#22191a", quiet: "#524343", accent: "#8f4a4f", warn: "#8a5100", danger: "#ba1a1a", wall: ["#f3d6d6", "#c9a3a6"] }
    })
    property string mode: "dark"
    property real fontScale: 1
    readonly property var p: palettes[mode]
    // Colours as color values, the way Theme hands them out (the faces read .r .g .b).
    function col(c) { return Qt.darker(c, 1.0); }
    readonly property var ui: ({
        surface: col(p.surface), text: col(p.text), quiet: col(p.quiet), accent: col(p.accent), warn: col(p.warn), danger: col(p.danger),
        font: "Inter", mono: "JetBrainsMono Nerd Font", icons: icons.name, radius: 2, m: Bar.metrics(fontScale)
    })

    // The default bar, straight from the shell's defaults.
    readonly property var defaults: SettingsSpec.SPEC.barConfigs.def[0]
    property var config: defaults
    property var state: ({})    // per shot: which widget is hovered, open...

    // Made-up faces for each widget id: what the live widget in Widgets/ would show.
    function face(id) {
        const s = state;
        switch (id) {
        case "launcherButton": return { icon: "apps" };
        case "focusedWindow": return { text: "bar.js — archelon-linux-shell", quiet: true, max: 360 };
        case "clock": return { text: "18:42", after: "Mon 30 Nov", mono: true };
        case "weather": return { icon: "partly_cloudy_day", text: "7°", mono: true };
        case "music": return { icon: "music_note", text: s.music === false ? "" : "Teardrop · Massive Attack", quiet: true, max: Math.min(220, win.width * 0.12) };
        case "clipboard": return { icon: "content_paste" };
        case "archelonAgents": return { icon: "smart_toy", text: "42%", mono: true };
        case "cpuUsage": return { icon: "memory", text: s.cpu || "12%", mono: true, reserve: "100%", tint: s.cpuHot ? p.warn : "" };
        case "memUsage": return { icon: "developer_board", text: "38%", mono: true, reserve: "100%" };
        case "cpuTemp": return { icon: "device_thermostat", text: "54°", mono: true };
        case "diskUsage": return { icon: "storage", text: "61%", mono: true };
        case "network_speed_monitor": return { icon: "swap_vert", text: "1.2 M · 34 K", mono: true };
        case "notificationButton": return { icon: s.dnd ? "notifications_off" : "notifications", dot: !!s.unread, active: !!s.dnd };
        case "battery": return { icon: "battery_5_bar", text: "76%", mono: true };
        case "controlCenterButton": return { icons: ["wifi", "bluetooth", "volume_up"], open: s.open === "controlCenterButton" };
        case "network": return { icon: "wifi" };
        case "vpn": return { icon: "vpn_lock", active: true };
        case "bluetooth": return { icon: "bluetooth_connected" };
        case "volume": return { icon: "volume_up", text: "64%", mono: true };
        case "idleInhibitor": return { icon: "local_cafe", active: true };
        case "keyboard_layout_name": return { icon: "keyboard", text: "US", quiet: true };
        case "capsLockIndicator": return { icon: "shift_lock", active: true };
        case "privacyIndicator": return { icons: [{ name: "mic", color: p.accent }, { name: "screen_share", color: p.accent }] };
        case "powerMenuButton": return { icon: "power_settings_new" };
        case "systemUpdate": return { icon: "system_update_alt", text: "14", mono: true, active: true };
        case "notepadButton": return { icon: "sticky_note_2" };
        case "colorPicker": return { icon: "colorize" };
        }
        return null;
    }

    // The bar on a stand-in wallpaper, then its two ends at twice the size (for checking
    // alignment and spacing by eye).
    Rectangle {
        id: stage
        width: parent.width
        height: 56
        gradient: Gradient {
            GradientStop { position: 0; color: win.p.wall[0] }
            GradientStop { position: 1; color: win.p.wall[1] }
        }
    }

    ArchelonBarView {
        id: view
        parent: stage
        width: stage.width
        height: win.ui.m.height
        y: win.state.bottom ? stage.height - height : 0
        ui: win.ui
        transparency: win.config.transparency ?? 0.94
        leftItems: Bar.entries(win.config.leftWidgets, "left")
        centerItems: Bar.entries(win.config.centerWidgets, "center")
        rightItems: Bar.entries(win.config.rightWidgets, "right")
        capture: win.state.capture || ""
        captureTime: win.state.captureTime || ""
        delegate: Item {
            id: slot
            required property var modelData
            readonly property var f: win.face(modelData.id)
            readonly property bool hovered: win.state.hover === modelData.id
            // As Widgets/WindowTitle.qml: the title steps aside when the centre leaves it too little room.
            readonly property real room: view.leftLimit - view.leftPart.x - x - 2 * win.ui.m.pad
            visible: modelData.id !== "focusedWindow" || room >= 48
            implicitWidth: loader.item ? loader.item.implicitWidth : 0
            implicitHeight: win.ui.m.height
            width: implicitWidth
            height: implicitHeight

            Loader {
                id: loader
                sourceComponent: slot.modelData.id === "archelonIsland" ? island
                               : slot.modelData.id === "workspaceSwitcher" ? workspaces
                               : slot.modelData.id === "desktopMode" ? mode
                               : slot.modelData.id === "systemTray" ? tray
                               : slot.modelData.id === "spacer" ? spacer
                               : slot.modelData.id === "separator" ? separator
                               : slot.f ? cell : null
            }
            Component {
                id: cell
                BarCell {
                    ui: win.ui
                    icon: slot.f.icon || ""
                    icons: slot.f.icons || []
                    text: slot.f.text || ""
                    reserve: slot.f.reserve || ""
                    mono: !!slot.f.mono
                    quiet: !!slot.f.quiet
                    active: !!slot.f.active
                    open: !!slot.f.open
                    dot: !!slot.f.dot
                    tint: slot.f.tint || "transparent"
                    note: slot.f.note || ""
                    after: slot.f.after || ""
                    // The window title takes what's left up to the centre.
                    maxTextWidth: slot.modelData.id === "focusedWindow" ? Math.max(0, Math.min(400, slot.room)) : (slot.f.max || -1)
                    // The hover look, faked: the preview has no pointer.
                    Rectangle {
                        visible: slot.hovered
                        anchors.fill: parent
                        anchors.topMargin: win.ui.m.inset + 2
                        anchors.bottomMargin: win.ui.m.inset + 2
                        anchors.leftMargin: 2
                        anchors.rightMargin: 2
                        radius: height / 2
                        color: Qt.rgba(win.ui.text.r, win.ui.text.g, win.ui.text.b, 0.06)
                    }
                }
            }
            Component {
                id: island
                IslandFace {
                    ui: win.ui
                    reduceMotion: true
                    time: "18:42"
                    date: "Mon 30 Nov"
                    hasMedia: !!win.state.music
                    playing: win.state.music === "playing"
                    title: "Teardrop"
                    artist: "Massive Attack"
                    pinging: !!win.state.ping
                    pingApp: "Signal"
                    pingText: "Sam: are we still on for lunch tomorrow?"
                    hovered: win.state.hover === "archelonIsland"
                }
            }
            Component {
                id: mode
                ModeFace {
                    ui: win.ui
                    floating: !!win.state.classic
                    reduceMotion: true
                    hovered: win.state.hover === "desktopMode"
                }
            }
            Component {
                id: workspaces
                BarWorkspaces {
                    ui: win.ui
                    homeActive: !!win.state.home
                    items: (win.state.labels ? ["1", "2", "3", "4", "5"] : ["", "", "", "", ""]).map((label, i) => ({
                        label: label, active: !win.state.home && i === 1, occupied: i < 3, urgent: i === 3 && !!win.state.urgent
                    }))
                }
            }
            Component {
                id: tray
                BarTray {
                    ui: win.ui
                    openIndex: win.state.trayOpen ? 1 : -1
                    showHidden: !!win.state.trayHidden
                    items: ["a", "b", "c", "d"].map(n => ({ source: Qt.resolvedUrl("tray/" + n + ".svg"), hidden: n === "d" }))
                }
            }
            Component {
                id: spacer
                Item { implicitWidth: slot.modelData.options.size || 20; implicitHeight: win.ui.m.height }
            }
            Component {
                id: separator
                Item {
                    implicitWidth: 1
                    implicitHeight: win.ui.m.height
                    Rectangle { anchors.centerIn: parent; width: 1; height: Math.round(parent.height * 0.45); color: win.ui.quiet; opacity: 0.35 }
                }
            }
        }
    }

    Repeater {
        model: 2
        ShaderEffectSource {
            required property int index
            y: stage.height + 8 + index * (win.zoomHeight + 8)
            width: win.width
            height: win.zoomHeight
            sourceItem: stage
            sourceRect: Qt.rect(index === 0 ? 0 : stage.width - win.width / 2, 0, win.width / 2, stage.height)
            smooth: false
        }
    }

    function withRight(extra) {
        return Object.assign({}, defaults, { rightWidgets: extra });
    }

    // The shots: a state, then a picture.
    readonly property var steps: [
        ["default-dark", () => { mode = "dark"; config = defaults; state = { hover: "clipboard", unread: true, labels: true }; }],
        ["default-light", () => { mode = "light"; state = { unread: true, labels: true }; }],
        ["open-and-states", () => {
            mode = "dark";
            state = { open: "controlCenterButton", labels: true, cpu: "87%", cpuHot: true, dnd: true, urgent: true, trayOpen: true };
        }],
        ["home-and-hidden-tray", () => { state = { home: true, trayHidden: true, classic: true }; }],
        ["everything", () => {
            state = { labels: true };
            config = withRight(["systemTray", "privacyIndicator", "keyboard_layout_name", "capsLockIndicator", "network_speed_monitor",
                                "systemUpdate", "idleInhibitor", "separator", "network", "vpn", "bluetooth", "volume",
                                "notificationButton", "battery", "powerMenuButton"]);
        }],
        ["island-music", () => { mode = "dark"; config = defaults; state = { music: "playing" }; }],
        ["island-ping", () => { state = { ping: true }; }],
        ["island-light-music", () => { mode = "light"; state = { music: "paused", hover: "archelonIsland" }; }],
        ["font-scale-125", () => { mode = "dark"; config = defaults; fontScale = 1.25; state = {}; }],
        ["bottom", () => { fontScale = 1; state = { bottom: true }; }],
        ["recording", () => { state = { capture: "recording", captureTime: "1:07" }; }],
        ["recording-light", () => { mode = "light"; state = { capture: "recording", captureTime: "12:45" }; }],
        ["screenshot-copied", () => { mode = "dark"; state = { capture: "shot" }; }],
        ["recording-saved", () => { state = { capture: "saved" }; }],
        ["narrow-1280", () => { state = {}; win.width = 1280; }]
    ]
    property int step: 0
    Timer {
        interval: 300; running: true; repeat: true
        property bool shoot: false
        onTriggered: {
            if (!shoot) {
                if (win.step >= win.steps.length) { Qt.quit(); return; }
                win.steps[win.step][1]();
                shoot = true;
                return;
            }
            const name = win.steps[win.step][0];
            win.contentItem.grabToImage(r => r.saveToFile("out/" + name + ".png"));
            win.step++;
            shoot = false;
        }
    }
}
