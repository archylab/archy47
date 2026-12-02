// Renders Archelon's lock screen view (shell/src/Modules/ArchelonLock/ArchelonLockView.qml)
// to PNGs with made-up values: tests/lock-preview/run.sh -> tests/lock-preview/out/*.png
// Offscreen Qt renders in software, so shader and texture effects (the wallpaper blur, the
// round picture) don't show here: blur is 0 and there's no picture, so the initial shows.
import QtQuick
import QtQuick.Window
import "../../shell/src/Modules/ArchelonLock"

Window {
    id: win
    width: 1600; height: 1000; visible: true
    color: "black"

    readonly property var args: Qt.application.arguments
    FontLoader { id: icons; source: "file://" + win.args[win.args.length - 4] }
    FontLoader { id: sans; source: "file://" + win.args[win.args.length - 3] }
    FontLoader { id: mono; source: "file://" + win.args[win.args.length - 2] }
    readonly property string wall: win.args[win.args.length - 1]

    ArchelonLockView {
        id: view
        anchors.fill: parent
        accent: "#e11d48"
        danger: "#ff6b81"
        font: sans.name
        mono: mono.name
        clockFont: mono.name
        iconFont: icons.name
        radius: 6
        reduceMotion: true
        wallpaper: win.wall !== "none" ? "file://" + win.wall : ""
        blur: 0
        timeText: "09:41"
        dateText: "Monday 30 November"
        userName: "Kieran"
        layoutText: "gb"
        weatherText: "7°"
        weatherIcon: "partly_cloudy_day"
        batteryLevel: 82
        notifCount: 3
        notifMode: 1
        notifGroups: [
            { app: "Signal", count: 2, summary: "Sam", body: "Are we still on for lunch tomorrow? I can book the place near the station." },
            { app: "Thunderbird", count: 1, summary: "Your order has shipped", body: "Track it with the link below." }
        ]
        mediaTitle: "Teardrop"
        mediaArtist: "Massive Attack"
        mediaPlaying: true
        powerActions: [
            { id: "suspend", icon: "bedtime", label: "Sleep" },
            { id: "reboot", icon: "restart_alt", label: "Restart" },
            { id: "poweroff", icon: "power_settings_new", label: "Shut down" }
        ]
    }

    property var steps: [
        ["1-idle", () => {}],
        ["2-typing", () => { view.typedLength = 9; }],
        ["3-checking", () => { view.busy = true; view.placeholder = "Checking…"; view.typedLength = 0; }],
        ["4-wrong", () => { view.busy = false; view.placeholder = "Password"; view.failed = true; view.message = "Wrong password. Try again."; view.capsLock = true; view.shake(); }],
        ["5-fingerprint", () => { view.failed = false; view.capsLock = false; view.fingerprint = true; view.message = "Or touch the fingerprint reader"; view.messageIsHint = true; view.securityKey = true; }],
        ["6-notifications-power", () => { view.fingerprint = false; view.message = ""; view.securityKey = false; view.notifMode = 3; view.armedAction = "poweroff"; view.statusBackground = true; view.ampmText = "AM"; }],
        ["7-small-portrait", () => { win.width = 900; win.height = 1400; view.armedAction = ""; view.notifMode = 2; view.statusBackground = false; view.ampmText = ""; }],
        ["8-no-wallpaper-no-avatar", () => { win.width = 1366; win.height = 768; view.wallpaper = ""; view.mediaTitle = ""; view.notifCount = -1; view.notifGroups = []; view.batteryLevel = 12; view.batteryLow = true; view.layoutText = ""; view.weatherText = ""; }],
        ["9-typing-mode-hidden", () => { view.showField = false; view.showAvatar = false; view.showDate = false; }]
    ]
    property int step: 0
    Timer {
        interval: 400; running: true; repeat: true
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
