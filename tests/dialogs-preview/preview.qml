// Renders Archelon's dialogs (the views the shell's dialogs fill) to PNGs, offscreen,
// with made-up values:  tests/dialogs-preview/run.sh -> tests/dialogs-preview/out/*.png
import QtQuick
import QtQuick.Window
import "../../shell/src/Modules/ArchelonDialogs/views"

Window {
    id: win
    width: 900
    height: 760
    visible: true
    color: "#000000"

    FontLoader { id: icons; source: "file://" + Qt.application.arguments[Qt.application.arguments.length - 2] }
    FontLoader { id: sans; source: "file://" + Qt.application.arguments[Qt.application.arguments.length - 1] }

    // Archelon's Agent look: near-black surface, crimson accent.
    function c(v) { return Qt.lighter(v, 1.0); }
    readonly property var ui: ({
        surface: c("#121012"), text: c("#f0dede"), muted: c("#a8999a"), accent: c("#ffb3b6"), onAccent: c("#561d22"),
        danger: c("#ffb4ab"), font: sans.name, mono: "monospace", iconFont: icons.name, radius: 2
    })
    readonly property var procs: [
        { pid: 2412, name: "firefox", detail: "2412 · kieran · /usr/lib/firefox/firefox", cpu: "38.2 %", mem: "1.4 GB", hot: false },
        { pid: 1890, name: "Hyprland", detail: "1890 · kieran", cpu: "6.1 %", mem: "212 MB", hot: false },
        { pid: 3001, name: "quickshell", detail: "3001 · kieran · qs -p /usr/share/archelon/shell", cpu: "4.0 %", mem: "388 MB", hot: false },
        { pid: 4410, name: "cc1plus", detail: "4410 · kieran · building", cpu: "97.0 %", mem: "640 MB", hot: true },
        { pid: 812, name: "pipewire", detail: "812 · kieran", cpu: "1.2 %", mem: "24 MB", hot: false },
        { pid: 1, name: "systemd", detail: "1 · root", cpu: "0.0 %", mem: "14 MB", hot: false }
    ]

    readonly property var shots: [
        { name: "wifi-password", w: 460, comp: wifiPassword },
        { name: "wifi-hidden-enterprise", w: 460, comp: wifiEnterprise },
        { name: "vpn-certificate", w: 460, comp: vpnCert },
        { name: "bluetooth-confirm", w: 420, comp: btConfirm },
        { name: "wifi-qr", w: 340, comp: qr },
        { name: "network-info", w: 560, comp: netInfo },
        { name: "switch-user", w: 440, comp: switchUser },
        { name: "workspace-rename", w: 380, comp: rename },
        { name: "display-confirm", w: 440, comp: display },
        { name: "open-with", w: 480, comp: openWith },
        { name: "keybinds", w: 620, comp: keys },
        { name: "processes", w: 720, comp: processes },
        { name: "clipboard", w: 640, comp: clipboard },
        { name: "clipboard-empty", w: 640, comp: clipboardEmpty },
        { name: "toasts", w: 640, comp: toasts, bare: true }
    ]

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#3a1a20" }
            GradientStop { position: 1; color: "#120b0c" }
        }
    }
    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.32) }

    property int index: 0
    property var shot: shots[0]
    Rectangle {
        id: card
        visible: !win.shot.bare
        width: win.shot.w
        height: loader.item ? loader.item.height : 100
        anchors.centerIn: parent
        radius: win.ui.radius
        color: win.ui.surface
        border.width: 1
        border.color: Qt.rgba(win.ui.accent.r, win.ui.accent.g, win.ui.accent.b, 0.6)
    }
    Loader {
        id: loader
        x: win.shot.bare ? 40 : card.x
        y: win.shot.bare ? 40 : card.y
        width: win.shot.w
        sourceComponent: win.shot.comp
    }

    Component { id: wifiPassword
        FormView { ui: win.ui; width: 460
            form: ({ icon: "wifi_password", title: "Join Larkspur", subtitle: "This network needs a password",
                     fields: [{ key: "password", label: "Password", secret: true }], required: ["password"], action: "Connect",
                     error: "That password didn't work. Try again." })
            Component.onCompleted: reset({ password: "hunter22" }) } }
    Component { id: wifiEnterprise
        FormView { ui: win.ui; width: 460
            form: ({ icon: "wifi_find", title: "Join a hidden network", subtitle: "Its name and password",
                     fields: [{ key: "ssid", label: "Network name" }, { key: "username", label: "User name" }, { key: "password", label: "Password", secret: true }],
                     choices: [{ key: "eap", label: "Sign-in method", options: [["peap", "PEAP"], ["ttls", "TTLS"], ["pwd", "PWD"]] },
                               { key: "phase2", label: "Inner method", options: [["mschapv2", "MSCHAPv2"], ["gtc", "GTC"], ["md5", "MD5"]] }],
                     required: ["ssid", "username", "password"], action: "Connect" })
            Component.onCompleted: reset({ ssid: "eduroam", eap: "peap", phase2: "mschapv2" }) } }
    Component { id: vpnCert
        FormView { ui: win.ui; width: 460
            form: ({ icon: "gpp_maybe", title: "Trust this VPN server?", subtitle: "Office VPN",
                     warning: { text: "The server's certificate changed since you last trusted it. Only go on if you know the new fingerprint.",
                                detail: "SHA256:9f:2c:41:aa:0e:77:c1:3b:5d:88:12:ef:90:4a:6b:d2:11:03:9c:7e", error: true },
                     toggles: [{ key: "save", label: "Remember" }], required: [], action: "Trust" })
            Component.onCompleted: reset({ save: true }) } }
    Component { id: btConfirm
        FormView { ui: win.ui; width: 420
            form: ({ icon: "bluetooth", title: "Pair with WH-1000XM4", subtitle: "Does the device show this code?",
                     warning: { text: "Code", detail: "048213" }, required: [], action: "It matches" }) } }
    Component { id: qr
        QrView { ui: win.ui; width: 340; icon: "qr_code_2"; title: "Larkspur"; subtitle: "Scan to join this network"
            buttons: [{ label: "Copy picture", key: "copy" }, { label: "Close", key: "close", primary: true }] } }
    Component { id: netInfo
        TextView { ui: win.ui; width: 560; icon: "wifi"; title: "Larkspur"; subtitle: "Connection details"
            text: "Signal: 78 %\nFrequency: 5180 MHz (channel 36)\nSecurity: WPA3 Personal\nSpeed: 866 Mb/s\n\nIPv4: 192.168.1.42/24\nGateway: 192.168.1.1\nDNS: 1.1.1.1, 9.9.9.9\nIPv6: fe80::4a2:91ff:fe3c:1d0e/64\nMAC: 4c:22:91:3c:1d:0e" } }
    Component { id: switchUser
        ListSheet { ui: win.ui; width: 440; icon: "switch_account"; title: "Switch user"; subtitle: "Your session keeps running in the background"
            rows: [{ key: "3", icon: "person", title: "sam", detail: "Wayland · tty2" }, { key: "5", icon: "person", title: "guest", detail: "Text console · tty3" }]
            buttons: [{ label: "Close", key: "close", primary: true }] } }
    Component { id: rename
        FormView { ui: win.ui; width: 380
            form: ({ icon: "edit", title: "Name this workspace", subtitle: "Leave it empty for just its number",
                     fields: [{ key: "name", label: "Name", placeholder: "Writing, Music, …" }], required: [], action: "Rename" })
            Component.onCompleted: reset({ name: "Music" }) } }
    Component { id: display
        CountdownView { ui: win.ui; width: 440; icon: "monitor"; title: "Keep these display settings?"; seconds: 15; remaining: 11
            changes: ["eDP-1: Resolution → 2560x1600@120", "DP-2: Scale → 1.25"] } }
    Component { id: openWith
        PickView { ui: win.ui; width: 480; icon: "link"; title: "Open with…"; target: "https://archlinux.org/news/"; placeholder: "Search apps"
            rows: [{ title: "Firefox", icon: "public" }, { title: "Chromium", icon: "public" }, { title: "Zen Browser", icon: "public" }]
            selected: 0; rememberable: true; remember: true; rememberLabel: "Always open links with this app"
            buttons: [{ label: "Copy link", key: "copy" }, { label: "Cancel", key: "close" }] } }
    Component { id: keys
        KeysView { ui: win.ui; width: 620; icon: "keyboard"; title: "Shortcuts"; subtitle: "Super is the Windows key"; listHeight: 330
            rows: [{ keys: "Super + Space", title: "Beacon: apps, files, settings, answers", described: true },
                   { keys: "Super + V", title: "Clipboard history", described: true },
                   { keys: "Super + N", title: "Notifications", described: true },
                   { keys: "Super + ,", title: "Shell settings", described: true },
                   { keys: "Super + M", title: "Process list", described: true },
                   { keys: "Super + X", title: "Power menu", described: true },
                   { keys: "Super + Alt + L", title: "Lock screen", described: true },
                   { keys: "Super + Shift + /", title: "Show keybind cheatsheet", described: true },
                   { keys: "Super + Return", title: "Terminal", described: true },
                   { keys: "Super + 1", title: "workspace 1", described: false }] } }
    Component { id: processes
        ProcessView { ui: win.ui; width: 720; icon: "monitoring"; title: "Processes"; subtitle: "412 running"; listHeight: 280
            rows: win.procs; selectedPid: 4410; armedPid: -1
            stats: [{ label: "CPU", value: "34 %", fraction: 0.34 }, { label: "Memory", value: "9.2 GB of 31.1 GB", fraction: 0.3 }]
            buttons: [{ label: "Close", key: "close", primary: true }] } }
    Component { id: clipboard
        ClipboardView { ui: win.ui; width: 640; icon: "content_paste"; title: "Clipboard"; subtitle: "Enter pastes into the window you were in"
            listHeight: 330; pinnedCount: 2; selected: 1
            rows: [{ id: 1, text: "pkexec pacman -S --needed --noconfirm ripgrep", pinned: true, isImage: false },
                   { id: 2, text: "https://github.com/getarchelon/archelon-linux", pinned: false, isImage: false },
                   { id: 3, text: "Picture", detail: "image/png 1920x1080", pinned: false, isImage: true, image: "" },
                   { id: 4, text: "The quick brown fox jumps over the lazy dog, and keeps running far past the edge of this line", detail: "1.2 k characters", pinned: false, isImage: false },
                   { id: 5, text: "kieran@archelon", pinned: true, isImage: false }] } }
    Component { id: clipboardEmpty
        ClipboardView { ui: win.ui; width: 640; icon: "content_paste"; title: "Clipboard"; subtitle: "Enter pastes into the window you were in"
            tab: "saved"; rows: [] } }
    Component { id: toasts
        Column { spacing: 16
            ToastView { ui: win.ui; message: "Copied 42" }
            ToastView { ui: win.ui; level: 1; message: "Battery low: 12 % left" }
            ToastView { ui: win.ui; level: 2; message: "Couldn't change the power mode"; closable: true }
            ToastView { ui: win.ui; level: 2; message: "Pairing didn't work"; details: "org.bluez.Error.AuthenticationFailed"; expanded: true; closable: true }
        } }

    function next() {
        if (index >= shots.length) {
            Qt.quit();
            return;
        }
        shot = shots[index];
        timer.restart();
    }
    Timer {
        id: timer
        interval: 350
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
