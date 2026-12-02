// Renders Archelon Dock's face to PNGs, offscreen, with made-up apps:
//   tests/dock-preview/run.sh -> tests/dock-preview/out/*.png
// The panel, label and menu are the shell's own file (ArchelonDockView.qml); only the
// apps, the colours and the wallpaper behind are made up here.
import QtQuick
import QtQuick.Window
import "../../shell/src/Modules/ArchelonDock"

Window {
    id: win
    width: 900
    height: 240
    visible: true
    color: "#000000"

    readonly property var palettes: ({
        dark: { surface: "#271d1e", text: "#f0dede", quiet: "#d7c1c2", accent: "#ffb3b6", danger: "#ffb4ab", wall: ["#3a1a20", "#120b0c"] },
        light: { surface: "#fceae9", text: "#22191a", quiet: "#524343", accent: "#8f4a4f", danger: "#ba1a1a", wall: ["#f3d6d6", "#c9a3a6"] }
    })
    property string mode: "dark"
    readonly property var p: palettes[mode]
    function col(c) { return Qt.darker(c, 1.0); }
    readonly property string icons: "file:///usr/share/icons/hicolor/128x128/apps/"
    readonly property var apps: [
        { id: "google-chrome", name: "Google Chrome", icon: icons + "google-chrome.png", pinned: true, count: 2, focused: true },
        { id: "com.mitchellh.ghostty", name: "Ghostty", icon: icons + "com.mitchellh.ghostty.png", pinned: true, count: 1, minimized: 1 },
        { id: "com.system76.CosmicFiles", name: "Files", icon: icons + "com.system76.CosmicFiles.svg", pinned: true, count: 0 },
        { id: "code", name: "Visual Studio Code", icon: "", pinned: true, count: 0 },
        { id: "libreoffice-calc", name: "LibreOffice Calc", icon: icons + "libreoffice-calc.png", pinned: false, count: 1, first: true }
    ]

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: win.p.wall[0] }
            GradientStop { position: 1; color: win.p.wall[1] }
        }
    }

    ArchelonDockView {
        id: view
        anchors.fill: parent
        ui: ({ surface: win.col(win.p.surface), text: win.col(win.p.text), quiet: win.col(win.p.quiet),
               accent: win.col(win.p.accent), danger: win.col(win.p.danger), font: "Inter", radius: 2 })
        items: win.apps
    }

    // Each shot: a state, then a picture once it has settled (icons load asynchronously).
    readonly property var shots: [
        { name: "dark-up", mode: "dark" },
        { name: "dark-label", mode: "dark", hover: 1 },
        { name: "dark-menu", mode: "dark", menu: 0, rows: [{ action: "new", label: "New window" }, { action: "unpin", label: "Remove from Dock" }, { action: "close", label: "Close all 2 windows" }], menuHover: 1 },
        { name: "light-up", mode: "light", hover: 4 },
        { name: "dark-half-hidden", mode: "dark", hidden: 0.5 }
    ]
    property int shot: 0
    function apply(s) {
        mode = s.mode;
        view.hoverIndex = s.hover ?? -1;
        view.menuIndex = s.menu ?? -1;
        view.menuRows = s.rows ?? [];
        view.menuHover = s.menuHover ?? -1;
        view.hidden = s.hidden ?? 0;
    }
    Timer {
        interval: 400
        running: true
        repeat: true
        onTriggered: {
            if (win.shot >= win.shots.length) { Qt.quit(); return; }
            const s = win.shots[win.shot];
            win.apply(s);
            Qt.callLater(() => {
                const name = s.name;
                grabber.restart();
                grabber.name = name;
            });
            win.shot++;
        }
    }
    Timer {
        id: grabber
        property string name
        interval: 250
        onTriggered: win.contentItem.grabToImage(r => r.saveToFile("out/" + name + ".png"))
    }
}
