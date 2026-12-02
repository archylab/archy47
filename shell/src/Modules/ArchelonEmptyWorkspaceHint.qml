// Archelon: a quiet line in the middle of an empty workspace, so it never passes for
// Home (the desktop: wallpaper and widgets, which show only there). Names the
// workspace by its place in the row, as Super + 1..9 count (config/hypr/user/
// workspaces.lua). Hyprland only; below windows, above the wallpaper.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.DCommon.Widgets

Variants {
    model: Quickshell.screens

    PanelWindow {
        id: win
        required property var modelData
        screen: modelData

        readonly property var monitor: CompositorService.isHyprland ? Hyprland.monitorFor(modelData) : null
        readonly property var ws: monitor?.activeWorkspace ?? null
        readonly property bool empty: ws !== null && ws.id > 0 && (ws.toplevels?.values?.length ?? 1) === 0
            && CompositorService.hyprlandVisibleSpecialWorkspaceOnScreen(modelData) === ""
        // Its place in the row: numbered workspaces on this monitor, in order.
        readonly property int place: {
            if (!ws)
                return 0;
            const ids = (Hyprland.workspaces?.values ?? [])
                .filter(w => w.id > 0 && w.monitor === monitor)
                .map(w => w.id)
                .sort((a, b) => a - b);
            return ids.indexOf(ws.id) + 1;
        }

        visible: empty || card.opacity > 0
        WlrLayershell.namespace: "archelon:empty-workspace"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusiveZone: -1
        implicitWidth: card.width
        implicitHeight: card.height
        color: "transparent"
        mask: Region {}   // never takes a click

        Column {
            id: card
            spacing: Theme.spacingS
            opacity: win.empty ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 160 } }

            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Workspace " + (win.place > 0 ? win.place : "") + " · empty"
                font.pixelSize: Theme.fontSizeLarge
                color: Theme.surfaceText
                opacity: 0.75
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Super + Space opens an app  ·  Super + D goes Home"
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.surfaceVariantText
                opacity: 0.75
            }
        }
    }
}
