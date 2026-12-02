// Renders Archelon's notification popups, the centre and the indicators to PNGs, offscreen,
// with made-up notifications: tests/notifications-preview/run.sh -> out/*.png
import QtQuick
import QtQuick.Window
import "../../shell/src/Modules/ArchelonNotifications"
import "../../shell/src/Modules/ArchelonNotifications/notif.js" as N

Window {
    id: win
    width: 1280; height: 820; visible: true
    color: "#000000"

    FontLoader { id: icons; source: "file://" + Qt.application.arguments[Qt.application.arguments.length - 2] }
    FontLoader { id: sans; source: "file://" + Qt.application.arguments[Qt.application.arguments.length - 1] }

    // The Agent look: near-black surface, the accent at 55 % for outlines, 2 px corners.
    property color accent: "#e11d48"
    readonly property var ui: ({
        surface: "#0f0c0d", text: "#f0dede", quiet: "#a39193", accent: accent, danger: "#ffb4ab",
        line: Qt.rgba(accent.r, accent.g, accent.b, 0.55), hair: Qt.rgba(1, 1, 1, 0.1), font: sans.name, icons: icons.name, radius: 2, ms: 140
    })
    property bool compact: false
    property bool dnd: false
    property bool emptyCentre: false
    readonly property real now: new Date(2026, 10, 30, 18, 42).getTime()
    function ico(p) { return "file://" + p; }

    // A wallpaper-ish ground.
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#2a1216" }
            GradientStop { position: 1; color: "#07090c" }
        }
    }
    // A bar strip, for scale.
    Rectangle { width: parent.width; height: 32; color: "#0b0809" }

    // Popups, top right.
    Column {
        id: pops
        x: win.width - width - 10
        y: 42
        width: 380
        spacing: 8
        NotificationCardView {
            id: first
            width: parent.width
            ui: win.ui
            compact: win.compact
            app: "Signal"
            appIcon: win.ico("/usr/share/icons/hicolor/48x48/apps/google-chrome.png")
            image: win.ico("/usr/share/pixmaps/archlinux-logo.png")
            summary: "Maya Okafor"
            body: N.richBody("Are we still on for <b>7pm</b>? I booked the table by the window, see <a href=\"https://example.org\">the menu</a>.")
            time: "now"
            actions: [{ id: "default", text: "Open" }, { id: "mark", text: "Mark as read" }]
            canReply: true
            progress: 0.62
        }
        NotificationCardView {
            width: parent.width
            ui: win.ui
            compact: win.compact
            app: "Thunderbird"
            summary: "3 new messages"
            body: N.richBody("Weekly report, Invoice #2231 and one more")
            time: "2m"
            count: 3
            layered: true
        }
        NotificationCardView {
            width: parent.width
            ui: win.ui
            compact: win.compact
            app: "Power"
            summary: "Battery low"
            body: "8% left. Plug in soon, or the laptop will sleep in about 10 minutes."
            urgency: 2
            time: "now"
            actions: [{ id: "saver", text: "Power saver" }]
        }
    }

    // The centre, under a bar button on the right.
    NotificationCenterView {
        id: centre
        x: 10; y: 42
        width: 420
        height: implicitHeight
        maxHeight: 740
        ui: win.ui
        dnd: win.dnd
        dndStatus: "until 20:00"
        Rectangle {
            z: -1
            anchors.fill: parent
            radius: 2
            color: "#0f0c0d"
            border.width: 1
            border.color: win.ui.line
        }
        groups: win.emptyCentre ? [] : N.centre([], [
            { id: "1", sourceNotificationId: "11", timestamp: win.now - 30000, appName: "Signal", summary: "Maya Okafor", body: "Are we still on for 7pm?", urgency: 1 },
            { id: "2", sourceNotificationId: "12", timestamp: win.now - 600000, appName: "Signal", summary: "Sam", body: "Sent you a photo", urgency: 1 },
            { id: "3", sourceNotificationId: "13", timestamp: win.now - 3600000, appName: "Signal", summary: "Family", body: "Dinner at Gran's on Sunday", urgency: 1 },
            { id: "4", sourceNotificationId: "14", timestamp: win.now - 7200000, appName: "Signal", summary: "Maya Okafor", body: "Running late", urgency: 1 },
            { id: "5", sourceNotificationId: "15", timestamp: win.now - 120000, appName: "Archelon", summary: "Update ready", body: "Archelon 1.9 is ready to install. It takes about a minute.", urgency: 1 },
            { id: "6", sourceNotificationId: "16", timestamp: win.now - 90000000, appName: "Power", summary: "Battery low", body: "8% left", urgency: 2 }
        ]).map(g => Object.assign({}, g, { items: g.items.map(i => Object.assign({}, i, {
            timeText: N.ago(i.time, win.now, true), richBody: N.richBody(i.body),
            actions: i.app === "Archelon" ? [{ id: "install", text: "Install now" }] : []
        })) }))
    }

    // Indicators, bottom centre and right centre.
    Column {
        x: (win.width - 260) / 2
        y: win.height - height - 40
        spacing: 10
        OsdView { ui: win.ui; icon: N.volumeIcon(64, false); level: 0.64; valueText: "64%"; showValue: true }
        OsdView { ui: win.ui; icon: N.volumeIcon(40, true); level: 0.4; valueText: "Muted"; muted: true }
        OsdView { ui: win.ui; icon: "light_mode"; level: 0.8; valueText: "80%" }
        Row {
            spacing: 10
            OsdView { ui: win.ui; icon: "keyboard_capslock"; label: "Caps Lock on" }
            OsdView { ui: win.ui; icon: "keyboard"; label: "English (UK)"; lit: false }
        }
        OsdView { ui: win.ui; icon: "bolt"; label: N.profileLabel(2) }
    }
    OsdView {
        x: win.width - 60
        y: (win.height - height) / 2 + 160
        ui: win.ui; vertical: true; icon: "light_mode"; level: 0.45; valueText: "45%"; showValue: true
    }

    property var steps: [
        ["overview", () => {}],
        ["reply", () => { first.startReply(); }],
        ["compact-dnd", () => { win.compact = true; win.dnd = true; win.accent = "#3b82f6"; }],
        ["empty", () => { win.emptyCentre = true; win.compact = false; win.accent = "#e11d48"; }]
    ]
    property int step: 0
    Timer {
        interval: 400; running: true; repeat: true
        onTriggered: {
            if (win.step >= win.steps.length) { Qt.quit(); return; }
            win.steps[win.step][1]();
            const name = win.steps[win.step][0];
            Qt.callLater(() => win.contentItem.grabToImage(r => r.saveToFile("out/" + name + ".png")));
            win.step++;
        }
    }
}
