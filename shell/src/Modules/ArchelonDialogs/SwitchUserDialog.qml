// Switch to another user's session that's already running (logind). Replaces
// Modals/SwitchUserModal; PopoutService.switchUserModalLoader's item: showFromPowerMenu(),
// showFromLockScreen() (locks this session first), close(). Also opens when
// SessionsService asks (switchRequested).
import QtQuick
import Quickshell
import qs.Services
import "views"

Scope {
    id: root
    readonly property bool shouldBeVisible: win.shown
    property bool lockOnSwitch: false
    property var sessions: []

    function refresh() {
        SessionsService.refresh();
        sessions = SessionsService.otherSessions();
    }
    function showFromPowerMenu() {
        lockOnSwitch = false;
        refresh();
        win.open();
    }
    function showFromLockScreen() {
        lockOnSwitch = true;
        refresh();
        win.open();
    }
    function close() {
        win.close();
    }
    function kind(t) {
        return !t ? "" : t === "wayland" ? "Wayland" : t === "x11" ? "X11" : t === "tty" ? "Text console" : t.charAt(0).toUpperCase() + t.slice(1);
    }
    function switchTo(id) {
        if (lockOnSwitch && SessionService.loginctlAvailable)
            IdleService.lockRequested();
        SessionsService.activate(id, null);
        win.close();
    }

    Connections {
        target: SessionsService
        function onSwitchRequested() { root.showFromPowerMenu(); }
    }
    // The list fills in after refresh().
    Timer {
        interval: 600
        running: win.shown
        repeat: true
        onTriggered: root.sessions = SessionsService.otherSessions()
    }

    DialogWindow {
        id: win
        layer: "archelon:switch-user"
        cardWidth: 440
        onDismissed: root.close()
        ListSheet {
            ui: win.ui
            focus: true
            icon: "switch_account"
            title: "Switch user"
            subtitle: root.sessions.length ? "Your session keeps running in the background" : ""
            empty: "Nobody else is signed in. To sign in as someone else, log out first."
            rows: root.sessions.map(s => ({
                key: String(s.sessionId), icon: "person", title: s.username,
                detail: [root.kind(s.type), s.tty || s.seat || "remote"].filter(x => x).join(" · ")
            }))
            buttons: root.sessions.length || root.lockOnSwitch
                     ? [{ label: "Close", key: "close", primary: true }]
                     : [{ label: "Log out", key: "logout" }, { label: "Close", key: "close", primary: true }]
            onPicked: key => root.switchTo(key)
            onPressed: key => {
                if (key === "logout")
                    SessionService.logout();
                root.close();
            }
        }
    }
}
