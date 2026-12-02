// The power menu in the middle of the screen, over a dimmed desktop: what the power
// keybind, `archelon-shell ipc call powermenu toggle` and the control centre's power button open
// (replaces Modals/PowerMenuModal). DMSShell creates it in `powerMenuModalLoader`; it keeps
// the old one's handles: openCentered(), openFromControlCenter(rect, screen), close(),
// shouldBeVisible, and the powerActionRequested / lockRequested / switchUserRequested
// signals.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services

Scope {
    id: root

    property bool shouldBeVisible: false
    property var targetScreen: null

    signal powerActionRequested(string action, string title, string message)
    signal lockRequested
    signal switchUserRequested

    PowerActions { id: powerActions }

    function openCentered() {
        targetScreen = CompositorService.getFocusedScreen() ?? Quickshell.screens[0] ?? null;
        shouldBeVisible = true;
    }
    function openFromControlCenter(bounds, screen) {
        targetScreen = screen ?? CompositorService.getFocusedScreen() ?? Quickshell.screens[0] ?? null;
        shouldBeVisible = true;
    }
    function open() { openCentered(); }
    function close() { shouldBeVisible = false; }
    function toggle() { shouldBeVisible ? close() : openCentered(); }

    function run(id) {
        close();
        if (id === "lock")
            lockRequested();
        else if (id === "switchuser")
            switchUserRequested();
        else
            powerActionRequested(id, "", "");
    }

    PanelWindow {
        id: win
        visible: root.shouldBeVisible
        screen: root.targetScreen
        color: "transparent"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "archelon:power-menu"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        onVisibleChanged: if (visible) {
            menu.reset();
            menu.forceActiveFocus();
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.45)
            opacity: root.shouldBeVisible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 140 } }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
        PowerMenuView {
            id: menu
            anchors.centerIn: parent
            width: 280
            height: implicitHeight
            ui: powerActions.ui
            note: powerActions.who
            actions: powerActions.list
            confirm: powerActions.confirm
            onChosen: id => root.run(id)
            onCloseRequested: root.close()
            // Clicks on the menu stay on it.
            MouseArea {
                anchors.fill: parent
                z: -1
            }
        }
    }
}
