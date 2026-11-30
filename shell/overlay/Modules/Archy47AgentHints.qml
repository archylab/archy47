// Archy47: shortcut hints along the bottom edge while the agent surface (Super + C,
// Hyprland's special:agent workspace) is open on that screen. The surface's bottom
// gap (config/hypr/user/rules.lua) leaves room for it.
import QtQuick
import Quickshell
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

        readonly property bool open: CompositorService.isHyprland
            && CompositorService.hyprlandVisibleSpecialWorkspaceOnScreen(modelData) === "special:agent"

        visible: open || pill.opacity > 0
        WlrLayershell.namespace: "archy47:agent-hints"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusiveZone: -1
        anchors.bottom: true
        margins.bottom: 10
        implicitWidth: pill.width
        implicitHeight: pill.height
        color: "transparent"

        readonly property var hints: [
            { keys: ["Super", "C"], label: "Hide" },
            { keys: ["Super", "Shift", "+"], label: "Add agent" },
            { keys: ["Super", "Alt", "A"], label: "Shuffle" },
            { keys: ["Super", "←→"], label: "Focus" },
            { keys: ["3 fingers", "←→"], label: "Swipe agents" },
            { keys: ["3 fingers", "↑↓"], label: "Swipe spaces" },
            { keys: ["Super", "G"], label: "Tabs" },
            { keys: ["Super", "Q"], label: "Close" }
        ]

        Rectangle {
            id: pill
            width: row.implicitWidth + 32
            height: row.implicitHeight + 16
            radius: height / 2
            color: Theme.withAlpha(Theme.hostSurface, 0.86)
            border.width: 1
            border.color: Theme.withAlpha(Theme.surfaceText, 0.08)
            opacity: win.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 140 } }

            Row {
                id: row
                anchors.centerIn: parent
                spacing: 22

                Repeater {
                    model: win.hints

                    Row {
                        id: hint
                        required property var modelData
                        spacing: 4

                        Repeater {
                            model: hint.modelData.keys
                            Rectangle {
                                required property string modelData
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(height, cap.implicitWidth + 12)
                                height: cap.implicitHeight + 6
                                radius: 6
                                color: Theme.withAlpha(Theme.surfaceText, 0.07)
                                border.width: 1
                                border.color: Theme.withAlpha(Theme.surfaceText, 0.10)
                                StyledText {
                                    id: cap
                                    anchors.centerIn: parent
                                    text: parent.modelData
                                    color: Theme.surfaceText
                                    font.pixelSize: Theme.fontSizeSmall - 1
                                    font.weight: Font.Medium
                                }
                            }
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            leftPadding: 5
                            text: hint.modelData.label
                            color: Theme.withAlpha(Theme.surfaceText, 0.6)
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }
                }
            }
        }
    }
}
