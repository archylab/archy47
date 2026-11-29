// Predarch: shortcut hints along the bottom edge while the agent surface (Super + `,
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
        WlrLayershell.namespace: "predarch:agent-hints"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusiveZone: -1
        anchors.bottom: true
        margins.bottom: 10
        implicitWidth: pill.width
        implicitHeight: pill.height
        color: "transparent"

        readonly property var hints: [
            { keys: ["Super", "`"], label: "Hide" },
            { keys: ["Super", "Shift", "`"], label: "Add agent" },
            { keys: ["Super", "Alt", "`"], label: "Shuffle" },
            { keys: ["Super", "←→"], label: "Focus" },
            { keys: ["Super", "G"], label: "Tabs" },
            { keys: ["Super", "Q"], label: "Close" }
        ]

        Rectangle {
            id: pill
            width: row.implicitWidth + 28
            height: row.implicitHeight + 14
            radius: height / 2
            color: Theme.withAlpha(Theme.hostSurface, 0.92)
            border.width: 1
            border.color: Theme.withAlpha(Theme.outline, 0.18)
            opacity: win.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 140 } }

            Row {
                id: row
                anchors.centerIn: parent
                spacing: 18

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
                                radius: 5
                                color: Theme.withAlpha(Theme.primary, 0.16)
                                StyledText {
                                    id: cap
                                    anchors.centerIn: parent
                                    text: parent.modelData
                                    color: Theme.primary
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                            }
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            leftPadding: 4
                            text: hint.modelData.label
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }
                }
            }
        }
    }
}
