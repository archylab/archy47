// Renders Archelon's control centre view to PNGs, offscreen, with made-up values:
//   tests/controlcenter-preview/run.sh -> tests/controlcenter-preview/out/*.png
// The view and its parts are the shell's own files; only the values are made up here.
import QtQuick
import QtQuick.Window
import "../../shell/src/Modules/ArchelonControlCenter"

Window {
    id: win
    width: 440 * 2 + 24 * 3
    height: 760
    visible: true
    color: "#000000"

    FontLoader { id: icons; source: "file://" + Qt.application.arguments[Qt.application.arguments.length - 2] }
    FontLoader { id: sans; source: "file://" + Qt.application.arguments[Qt.application.arguments.length - 1] }

    // matugen's crimson scheme, as Theme hands it out (surfaceContainer, primary...).
    readonly property var palettes: ({
        dark: { surface: "#271d1e", text: "#f0dede", muted: "#d7c1c2", accent: "#ffb3b6", onAccent: "#561d22", danger: "#ffb4ab", wall: ["#3a1a20", "#120b0c"] },
        light: { surface: "#fceae9", text: "#22191a", muted: "#524343", accent: "#8f4a4f", onAccent: "#ffffff", danger: "#ba1a1a", wall: ["#f3d6d6", "#c9a3a6"] }
    })
    property string mode: "dark"
    readonly property var p: palettes[mode]
    function c(v) { return Qt.lighter(v, 1.0); }   // a real color, as Theme's are
    readonly property var ui: ({
        surface: c(p.surface), alpha: 0.96, text: c(p.text), muted: c(p.muted), accent: c(p.accent), onAccent: c(p.onAccent),
        danger: c(p.danger), font: sans.name, mono: "monospace", iconFont: icons.name, radius: 2
    })

    property var shot: ({})
    readonly property var tilesAll: [
        { id: "wifi", icon: "signal_wifi_4_bar", title: "Wi-Fi", sub: "Larkspur", on: true, detail: "wifi" },
        { id: "bluetooth", icon: "bluetooth", title: "Bluetooth", sub: "WH-1000XM4 · 80 %", on: true, detail: "bluetooth" },
        { id: "dnd", icon: "do_not_disturb_on", title: "Do not disturb", sub: "Off", on: false },
        { id: "night", icon: "nightlight", title: "Night light", sub: "4500 K", on: true },
        { id: "power", icon: "balance", title: "Power mode", sub: "Balanced", on: false, detail: "power" },
        { id: "idle", icon: "coffee", title: "Keep awake", sub: "Off", on: false },
        { id: "vpn", icon: "vpn_key", title: "VPN", sub: "Not connected", on: false, detail: "vpn" },
        { id: "display", icon: "monitor", title: "Display profile", sub: "Desk", on: true, detail: "display" }
    ]
    readonly property var levelsAll: [
        { id: "volume", icon: "volume_up", label: "Volume · Built-in Audio", value: 62, max: 100, detail: "output" },
        { id: "mic", icon: "mic", label: "Microphone · Built-in Audio", value: 40, max: 100, detail: "input" },
        { id: "brightness:a", icon: "brightness_6", label: "Brightness · Built-in screen", value: 75, min: 1, max: 100 },
        { id: "brightness:b", icon: "brightness_5", label: "Brightness · DELL U2723QE", value: 40, min: 0, max: 100 }
    ]

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: win.p.wall[0] }
            GradientStop { position: 1; color: win.p.wall[1] }
        }
    }

    ControlCenterView {
        id: left
        x: 24
        y: 24
        width: 420
        ui: win.ui
        user: ({ name: "Kieran", sub: "kieran@archelon", initial: "K" })
        tiles: win.shot.tiles || win.tilesAll
        levels: win.shot.levels || win.levelsAll
        media: win.shot.noMedia ? null : { title: "Teardrop", artist: "Massive Attack", playing: true }
        battery: win.shot.noBattery ? null : { icon: "battery_5_bar", text: "76 %", detail: "3h 12m left" }
    }
    ControlCenterView {
        id: right
        x: 24 * 2 + 420
        y: 24
        width: 420
        ui: win.ui
        user: left.user
        tiles: left.tiles
        levels: left.levels
        section: win.shot.section || "wifi"
        detail: win.shot.detail || { title: "Wi-Fi", source: Qt.resolvedUrl("FakeWifi.qml"), settings: "network" }
    }

    readonly property var shots: [
        { name: "dark" },
        { name: "light", mode: "light" },
        { name: "outputs-and-desktop", section: "output", detail: { title: "Sound output", source: Qt.resolvedUrl("FakeOutputs.qml"), settings: "sound" },
          noBattery: true, noMedia: true, tiles: tilesAll.slice(0, 6), levels: levelsAll.slice(0, 2).concat([levelsAll[3]]) }
    ]
    property int index: 0
    function next() {
        if (index >= shots.length) {
            Qt.quit();
            return;
        }
        const s = shots[index];
        mode = s.mode || "dark";
        shot = s;
        timer.restart();
    }
    Timer {
        id: timer
        interval: 400
        onTriggered: {
            const s = win.shots[win.index];
            win.contentItem.grabToImage(r => {
                r.saveToFile("out/" + s.name + ".png");
                win.index++;
                win.next();
            });
        }
    }
    Component.onCompleted: next()
}
