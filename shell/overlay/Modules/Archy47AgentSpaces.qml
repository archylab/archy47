// Archy47: the agent surface's left sidebar, shown while the surface (Super + C,
// Hyprland's special:agent workspace) is open on that screen. Lists the agent spaces
// (`archy47-agent spaces`); click one to switch to it, + to make a new one, × to remove
// one (a second click confirms when it has agents, which are closed). The surface's left gap (config/hypr/user/rules.lua) leaves room for it.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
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

        // [{ name, agents, current }] from `archy47-agent spaces` (agent counts).
        property var spaces: []
        // The current space, read straight from the file archy47-agent writes before it
        // moves any window, so a switch (click, swipe) lights up here at once.
        readonly property string currentName: currentFile.text().trim()
        // What the list shows: `spaces` with the current one taken from the file (and
        // a brand-new space shown before the next refresh knows it).
        readonly property var rows: {
            const cur = win.currentName;
            const list = win.spaces.map(s => ({ name: s.name, agents: s.agents, current: cur ? s.name === cur : s.current }));
            if (cur && !list.some(s => s.name === cur))
                list.push({ name: cur, agents: 0, current: true });
            return list;
        }

        FileView {
            id: currentFile
            path: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/archy47/agent-space"
            watchChanges: true
            printErrors: false
            onFileChanged: {
                currentFile.reload();
                refreshSoon.restart();
            }
        }

        // Agent counts follow windows opening, closing and moving, without polling.
        Connections {
            target: CompositorService.isHyprland ? Hyprland : null
            enabled: win.open
            function onRawEvent(event) {
                const n = event.name;
                if (n === "openwindow" || n === "closewindow" || n === "movewindowv2")
                    refreshSoon.restart();
            }
        }

        function refresh() {
            Proc.runCommand("archy47AgentSpaces." + (modelData.name || "screen"), ["/usr/local/bin/archy47-agent", "spaces"], (stdout, code) => {
                if (code !== 0) return;
                win.spaces = stdout.split("\n").filter(l => l.length > 0).map(l => {
                    const f = l.split("\t");
                    return { name: f[0], agents: parseInt(f[1]) || 0, current: f[2] === "*" };
                });
            }, 50);
        }
        function agentCmd(args) {
            Quickshell.execDetached(["/usr/local/bin/archy47-agent"].concat(args));
        }

        onOpenChanged: if (open) refresh()
        Timer {
            interval: 5000   // fallback only; events and the file drive updates
            running: win.open
            repeat: true
            onTriggered: win.refresh()
        }
        Timer {
            id: refreshSoon
            interval: 60
            onTriggered: win.refresh()
        }

        visible: open || panel.opacity > 0
        WlrLayershell.namespace: "archy47:agent-spaces"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusiveZone: 0
        anchors.left: true
        anchors.top: true
        anchors.bottom: true
        margins.left: 16
        margins.top: 8
        margins.bottom: 62
        implicitWidth: panel.width
        color: "transparent"

        Rectangle {
            id: panel
            width: 176
            height: parent.height
            radius: Math.max(10, Theme.cornerRadius)
            color: Theme.withAlpha(Theme.hostSurface, 0.86)
            border.width: 1
            border.color: Theme.withAlpha(Theme.surfaceText, 0.08)
            opacity: win.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 140 } }

            StyledText {
                id: heading
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.leftMargin: 16
                anchors.topMargin: 14
                text: "Spaces"
                color: Theme.withAlpha(Theme.surfaceText, 0.6)
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Medium
            }

            Flickable {
                anchors.top: heading.bottom
                anchors.bottom: addButton.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 8
                anchors.topMargin: 8
                contentHeight: list.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: list
                    width: parent.width
                    spacing: 2

                    Repeater {
                        model: win.rows

                        Rectangle {
                            id: row
                            required property var modelData
                            width: list.width
                            height: 34
                            radius: 8
                            color: modelData.current ? Theme.withAlpha(Theme.primary, 0.18)
                                 : rowMouse.containsMouse ? Theme.withAlpha(Theme.surfaceText, 0.07)
                                 : "transparent"
                            Behavior on color { ColorAnimation { duration: 90; easing.type: Easing.OutCubic } }

                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (!row.modelData.current) win.agentCmd(["space", row.modelData.name])
                            }

                            StyledText {
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.right: badge.left
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.name
                                elide: Text.ElideRight
                                color: row.modelData.current ? Theme.primary : Theme.surfaceText
                                font.pixelSize: Theme.fontSizeSmall + 1
                                font.weight: row.modelData.current ? Font.DemiBold : Font.Normal
                            }

                            // Agents in the space; on hover, × to remove it. A space with
                            // agents asks first ("Close 2?"), since removing closes them.
                            Rectangle {
                                id: badge
                                anchors.right: parent.right
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                readonly property bool removable: win.spaces.length > 1
                                readonly property bool hovered: rowMouse.containsMouse || removeMouse.containsMouse
                                property bool armed: false
                                onHoveredChanged: if (!hovered) armed = false
                                visible: row.modelData.agents > 0 || (removable && hovered)
                                width: Math.max(height, badgeText.implicitWidth + 12)
                                height: 20
                                radius: 10
                                color: armed ? Theme.withAlpha(Theme.error, 0.32)
                                     : removeMouse.containsMouse ? Theme.withAlpha(Theme.error, 0.22)
                                     : Theme.withAlpha(Theme.surfaceText, 0.08)
                                Behavior on width { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                                StyledText {
                                    id: badgeText
                                    anchors.centerIn: parent
                                    text: badge.armed ? "Close " + row.modelData.agents + "?"
                                        : (badge.removable && badge.hovered) ? "×"
                                        : String(row.modelData.agents)
                                    color: (badge.armed || removeMouse.containsMouse) ? Theme.error
                                                                                      : Theme.withAlpha(Theme.surfaceText, 0.7)
                                    font.pixelSize: Theme.fontSizeSmall - 1
                                    font.weight: badge.armed ? Font.DemiBold : Font.Normal
                                }
                                Timer {
                                    interval: 3000
                                    running: badge.armed
                                    onTriggered: badge.armed = false
                                }
                                MouseArea {
                                    id: removeMouse
                                    anchors.fill: parent
                                    enabled: badge.removable
                                    hoverEnabled: true
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: {
                                        if (row.modelData.agents > 0 && !badge.armed) { badge.armed = true; return; }
                                        badge.armed = false;
                                        win.agentCmd(["space", "remove", row.modelData.name]);
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: addButton
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 8
                height: 34
                radius: 8
                color: addMouse.containsMouse ? Theme.withAlpha(Theme.surfaceText, 0.10)
                                              : Theme.withAlpha(Theme.surfaceText, 0.05)
                StyledText {
                    anchors.centerIn: parent
                    text: "+  New space"
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeSmall + 1
                }
                MouseArea {
                    id: addMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.agentCmd(["space", "new"])
                }
            }
        }
    }
}
