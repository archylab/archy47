// Renders Archelon's popout views to PNGs, offscreen, with made-up values:
//   tests/popouts-preview/run.sh -> tests/popouts-preview/out/*.png
// The views are the shell's own files (Modules/ArchelonPopouts); only the values are made up.
import QtQuick
import QtQuick.Window
import "../../shell/src/Modules/ArchelonPopouts"

Window {
    id: win
    width: 1460
    height: 1100
    visible: true
    color: "#000000"

    FontLoader { id: icons; source: "file://" + Qt.application.arguments[Qt.application.arguments.length - 2] }
    FontLoader { id: sans; source: "file://" + Qt.application.arguments[Qt.application.arguments.length - 1] }

    readonly property var palettes: ({
        dark: { surface: "#271d1e", text: "#f0dede", muted: "#d7c1c2", accent: "#ffb3b6", onAccent: "#561d22", danger: "#ffb4ab", wall: ["#3a1a20", "#120b0c"] },
        light: { surface: "#fceae9", text: "#22191a", muted: "#524343", accent: "#8f4a4f", onAccent: "#ffffff", danger: "#ba1a1a", wall: ["#f3d6d6", "#c9a3a6"] }
    })
    property string mode: "dark"
    property bool alt: false
    readonly property var p: palettes[mode]
    function c(v) { return Qt.lighter(v, 1.0); }
    readonly property var ui: ({
        surface: c(p.surface), alpha: 0.96, text: c(p.text), muted: c(p.muted), accent: c(p.accent), onAccent: c(p.onAccent),
        danger: c(p.danger), font: sans.name, mono: "monospace", iconFont: icons.name, radius: 2
    })

    readonly property date now: new Date(2026, 10, 30, 14, 20)
    readonly property var history: {
        const end = 1764512400, rows = [];
        for (let i = 0; i <= 48; i++) {
            const t = end - (48 - i) * 900;
            const lvl = i < 14 ? 40 + i * 4 : i < 20 ? 96 : Math.max(20, 96 - (i - 20) * 2.6);
            rows.push([t, lvl, i < 14 ? 1 : i < 20 ? 4 : 2]);
        }
        return rows;
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: win.p.wall[0] }
            GradientStop { position: 1; color: win.p.wall[1] }
        }
    }

    TodayView {
        id: today
        x: 24
        y: 24
        ui: win.ui
        now: win.now
        selected: win.alt ? new Date(2026, 11, 3) : win.now
        month: win.alt ? new Date(2026, 11, 1) : new Date(2026, 10, 1)
        weekStart: 1
        weekNumbers: win.alt
        calendarAvailable: !win.alt
        eventDays: ({ "2026-11-30": true, "2026-11-12": true, "2026-12-03": true, "2026-11-21": true })
        events: win.alt ? [] : [
            { time: "09:30", title: "Stand-up", color: "#7dd3fc" },
            { time: "13:00", title: "Lunch with Sam", place: "The Fold, Bermondsey" },
            { time: "All day", title: "Ada's birthday", color: "#fca5a5" }
        ]
        weather: win.alt ? { state: "off" } : {
            state: "ok", icon: "partly_cloudy_day", temp: "9°", condition: "Partly cloudy", place: "London", high: "11°", low: "4°",
            hours: [{ time: "15:00", icon: "partly_cloudy_day", temp: "10°" }, { time: "16:00", icon: "cloud", temp: "9°" }, { time: "17:00", icon: "rainy", temp: "8°" },
                    { time: "18:00", icon: "rainy", temp: "7°" }, { time: "19:00", icon: "nights_stay", temp: "6°" }, { time: "20:00", icon: "nights_stay", temp: "6°" }],
            days: [{ day: "Today", icon: "partly_cloudy_day", low: "4°", high: "11°", rain: 20 }, { day: "Tuesday", icon: "rainy", low: "5°", high: "9°", rain: 80 },
                   { day: "Wednesday", icon: "cloud", low: "3°", high: "8°", rain: 10 }, { day: "Thursday", icon: "sunny", low: "1°", high: "7°", rain: 0 },
                   { day: "Friday", icon: "ac_unit", low: "-2°", high: "4°", rain: 40 }]
        }
        media: win.alt ? null : { title: "Teardrop", artist: "Massive Attack", playing: true }
    }

    BatteryView {
        x: 24 + 660 + 24
        y: 24
        ui: win.ui
        battery: win.alt ? { level: 64, icon: "battery_charging_60", state: "Charging", time: "Full in 48m", charging: true }
                         : { level: 18, icon: "battery_1_bar", state: "On battery", time: "1h 05m left", low: true }
        stats: [{ label: "Health", value: "87 %" }, { label: "Capacity", value: "48.2 Wh" }, { label: "Power", value: win.alt ? "+31.4 W" : "-9.8 W" }]
        profiles: [{ id: 0, name: "Saver", icon: "energy_savings_leaf" }, { id: 1, name: "Balanced", icon: "balance" }, { id: 2, name: "Performance", icon: "speed" }]
        profile: 1
        history: win.alt ? [] : win.history
        rangeStart: win.history[0][0]
        rangeEnd: win.history[win.history.length - 1][0]
        devices: win.alt ? [] : [{ name: "MX Master 3", icon: "mouse", level: 70 }]
    }

    DurationView {
        x: 24 + 660 + 24 + 360 + 24
        y: 24
        ui: win.ui
        title: win.alt ? "Keep awake" : "Do not disturb"
        icon: win.alt ? "coffee" : "do_not_disturb_on"
        active: !win.alt
        status: "On until 16:00"
        options: win.alt ? [{ label: "For 15 minutes" }, { label: "For 1 hour" }, { label: "Until I turn it off" }]
                         : [{ label: "For 15 minutes" }, { label: "For 30 minutes" }, { label: "For 1 hour" }, { label: "For 3 hours" }, { label: "For 8 hours" }, { label: "Until tomorrow morning" }, { label: "Until I turn it off" }]
        current: win.alt ? 1 : -1
    }

    PowerMenuView {
        id: power
        x: 24 + 660 + 24 + 360 + 24
        y: 440
        ui: win.ui
        note: "kieran@archelon"
        actions: [{ id: "lock", label: "Lock", icon: "lock", key: "L" }, { id: "suspend", label: "Sleep", icon: "bedtime", key: "S" },
                  { id: "reboot", label: "Restart", icon: "restart_alt", key: "R" }, { id: "poweroff", label: "Shut down", icon: "power_settings_new", key: "P", danger: true },
                  { id: "logout", label: "Log out", icon: "logout", key: "X" }]
        armed: win.alt ? "poweroff" : ""
        current: win.alt ? 3 : -1
    }

    UpdatesView {
        x: 24
        y: today.y + today.implicitHeight + 24
        ui: win.ui
        status: win.alt ? { state: "on", title: "Up to date", lines: ["Archelon 0.9.0", "Checked automatically"] }
                        : { state: "warn", title: "An update is ready", lines: ["Archelon 0.9.0 · 0.9.1 is out", "2 system fixes wait for the next update", "Checked automatically"], notes: "x" }
        packages: win.alt ? { checking: true } : { count: 14, names: ["linux", "mesa", "firefox", "hyprland", "qt6-base", "pipewire", "systemd", "glibc", "openssl", "curl", "git", "ghostty", "vulkan-radeon", "noto-fonts"] }
    }

    ListPanel {
        x: 24 + 360 + 24
        y: 560
        ui: win.ui
        icon: "vpn_lock"
        title: "VPN"
        note: "Office"
        FakeVpn { ui: win.ui; width: 378 }
    }

    TrayMenuView {
        x: 24 + 360 + 24 + 380 + 24
        y: 560
        ui: win.ui
        title: "Nextcloud"
        nested: win.alt
        entries: win.alt ? [{ text: "Light" , check: 2, checked: false }, { text: "Dark", check: 2, checked: true }, { text: "Follow the system", check: 2 }]
                         : [{ text: "Open Nextcloud" }, { text: "Pause sync", check: 1, checked: true }, { separator: true },
                            { text: "Recent files", submenu: true }, { text: "Appearance", submenu: true }, { text: "Settings…", enabled: false }, { separator: true }, { text: "Quit" }]
        current: win.alt ? 1 : 3
    }

    readonly property var shots: [
        { name: "dark" },
        { name: "light", mode: "light" },
        { name: "states", alt: true }
    ]
    property int index: 0
    function next() {
        if (index >= shots.length) {
            Qt.quit();
            return;
        }
        const s = shots[index];
        mode = s.mode || "dark";
        alt = !!s.alt;
        timer.restart();
    }
    Timer {
        id: timer
        interval: 500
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
