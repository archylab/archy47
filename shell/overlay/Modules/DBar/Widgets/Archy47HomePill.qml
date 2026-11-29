// Archy47: the Home button left of the bar's workspaces (Hyprland only). It goes to the
// desktop, a workspace that always stays clear ("name:desktop", see
// config/hypr/user/workspaces.lua), and back again; lit while you are on it.
// shell/rebrand.py puts it in WorkspaceSwitcher.qml and hides that workspace's own pill.
import QtQuick
import Quickshell.Hyprland
import qs.Common
import qs.Modules.DBar
import qs.Services
import qs.DCommon.Widgets

Item {
    id: home

    required property var switcher   // the WorkspaceSwitcher: sizes, bar axis, screen

    readonly property bool followFocus: switcher.opt("workspaceFollowFocus")
    readonly property var monitor: followFocus ? Hyprland.focusedMonitor : Hyprland.monitorFor(switcher.parentScreen)
    readonly property bool active: monitor?.activeWorkspace?.name === "desktop"
    readonly property real side: Math.min(switcher.widgetThickness,
                                          Math.max(switcher.widgetThickness * switcher.compactRatio, switcher.labelSize + Theme.spacingS * 2))

    visible: CompositorService.isHyprland && !switcher.workspacesHiddenByOverview
    width: switcher.isVertical ? switcher.widgetThickness : side
    height: switcher.isVertical ? side : switcher.widgetThickness

    Rectangle {
        anchors.centerIn: parent
        width: home.side
        height: home.side
        radius: BarMetrics.pillRadius(home.side, BarMetrics.widgetStyle(home.switcher.barConfig))
        color: home.active ? Theme.withAlpha(Theme.primary, 0.22)
             : mouse.containsMouse ? Theme.withAlpha(Theme.surfaceText, 0.10)
             : "transparent"
        Behavior on color { ColorAnimation { duration: 120 } }

        DIcon {
            anchors.centerIn: parent
            name: "home"
            size: home.switcher.labelSize + 2
            color: home.active ? Theme.primary : Theme.withAlpha(Theme.surfaceText, mouse.containsMouse ? 0.9 : 0.6)
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            const screenName = home.switcher.parentScreen?.name;
            if (!home.followFocus && screenName && screenName !== Hyprland.focusedMonitor?.name)
                HyprlandService.focusMonitor(screenName);
            HyprlandService.focusWorkspace(home.active ? "previous" : "name:desktop");
        }
    }
}
