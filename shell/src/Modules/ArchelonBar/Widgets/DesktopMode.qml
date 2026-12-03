// desktopMode: the workspace in front tiles its windows (Keyboard) or lets them float
// (Classic), drawn as windows side by side or in a cascade (ModeFace.qml). A click turns
// every workspace one way or the other (Super + Shift + K); right click only this one
// (Super + L). Both are config/hypr/user/classic.lua, which writes the mode of the
// workspace in front to $XDG_RUNTIME_DIR/archelon-desktop-mode.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: face.implicitWidth
    shown: CompositorService.isHyprland

    property bool floating: false
    FileView {
        id: modeFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/archelon-desktop-mode"
        watchChanges: true
        printErrors: false
        onFileChanged: modeFile.reload()
        onLoaded: root.floating = modeFile.text().trim() === "classic"
        onLoadFailed: root.floating = false
    }

    ModeFace {
        id: face
        ui: root.ui
        floating: root.floating
        hovered: mouse.containsMouse
        pressed: mouse.pressed
        reduceMotion: SettingsData.reduceMotion
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: event => root.activate(event.button)
    }

    function activate(button) {
        const call = button === Qt.RightButton ? "toggle_workspace" : "toggle";
        Quickshell.execDetached(["hyprctl", "eval", "require(\"user.classic\")." + call + "()"]);
    }
}
