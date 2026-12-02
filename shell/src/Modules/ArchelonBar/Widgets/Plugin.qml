// plugin:<plugin>:<widget>: a widget an Archelon plugin adds ([[widget]] with where = "bar"
// in its plugin.toml). What it shows comes from the plugin's Lua through
// ArchelonPluginHost ({text, icon, value, on, urgent, hidden}); it is drawn here like any
// bar widget. A click (or right click) runs the plugin's click action.
import QtQuick
import qs.Services
import ".."

ArchelonBarWidget {
    id: root

    readonly property var def: ArchelonPluginHost.widgetDef(root.widgetId)
    readonly property var face: ArchelonPluginHost.face(root.widgetId)

    implicitWidth: cell.implicitWidth
    // Gone with its plugin (turned off, removed), when it says hidden, and not meant for the bar.
    shown: !!def && def.where.includes("bar") && !face.hidden

    BarCell {
        id: cell
        ui: root.ui
        icon: root.face.error ? "error" : root.face.icon
        text: root.face.text || (root.face.value >= 0 ? Math.round(root.face.value * 100) + "%" : "")
        mono: root.face.mono || (!root.face.text && root.face.value >= 0)
        active: root.face.on
        quiet: !root.face.on && !root.face.text && !root.face.urgent
        tint: root.face.urgent || root.face.error ? root.ui.danger : "transparent"
        maxTextWidth: 240
        onClicked: button => root.activate(button)
    }

    function activate(button) {
        ArchelonPluginHost.click(root.widgetId, button === Qt.RightButton ? "right" : button === Qt.MiddleButton ? "middle" : "left");
    }
}
