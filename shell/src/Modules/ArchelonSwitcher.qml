// Archelon's Alt + Tab: hold Alt and your windows show, the most recent first, each as a
// live picture with its app and title; Tab moves on, letting go of Alt goes there.
//
// Hyprland's side (config/hypr/user/switcher.lua) keeps the list and the choice, and
// writes them to $XDG_RUNTIME_DIR/archelon-switcher: "hide", or "show <n>" and then the
// windows' addresses one per line (<n>, from 1, is the one picked). This only draws it,
// on the screen in front, and never takes the keyboard (letting go of Alt must reach
// Hyprland). A click on a window goes there.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Common
import qs.Services
import qs.DCommon.Widgets

Scope {
    id: root

    property bool open: false
    property int current: 0          // from 0
    property var addresses: []

    function bare(a) {
        return String(a ?? "").toLowerCase().replace(/^0x/, "");
    }

    readonly property var windows: {
        if (!open || !CompositorService.isHyprland)
            return [];
        void Hyprland.toplevels?.values;
        const all = Hyprland.toplevels?.values ?? [];
        return addresses.map(a => all.find(h => bare(h.address) === bare(a))).filter(h => !!h);
    }

    FileView {
        id: switcherState
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/archelon-switcher"
        watchChanges: true
        printErrors: false
        onFileChanged: switcherState.reload()
        onLoaded: {
            const lines = switcherState.text().split("\n").map(l => l.trim()).filter(l => l !== "");
            if (lines.length === 0)
                return;   // caught mid-write: the next change says what to do
            const m = lines[0].match(/^show (\d+)$/);
            if (!m) {
                root.open = false;
                return;
            }
            const list = lines.slice(1).filter(a => /^(0x)?[0-9a-fA-F]+$/.test(a));
            if (!root.open)
                Hyprland.refreshToplevels();
            root.addresses = list;
            root.current = Math.max(0, Math.min(list.length - 1, parseInt(m[1]) - 1));
            root.open = list.length > 0;
        }
    }

    function pick(i) {
        Quickshell.execDetached(["hyprctl", "eval", `require("user.switcher").pick(${i + 1})`]);
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win

            required property var modelData
            readonly property bool here: root.open && root.windows.length > 0
                                         && modelData.name === (Hyprland.focusedMonitor?.name ?? "")

            // Cards: a picture of the window, its app and title under it. As many to a
            // row as fit in most of the screen; past that, more rows.
            readonly property real pad: Theme.spacingL
            readonly property real shotW: 220
            readonly property real shotH: 138
            readonly property real labelH: Theme.fontSizeSmall * 2.4
            readonly property real cardW: shotW + 2 * Theme.spacingS
            readonly property real cardH: shotH + labelH + 2 * Theme.spacingS
            readonly property int count: root.windows.length
            readonly property int columns: Math.max(1, Math.min(count,
                Math.floor((modelData.width * 0.9 - 2 * pad + Theme.spacingS) / (cardW + Theme.spacingS))))
            readonly property int rows: Math.max(1, Math.ceil(count / columns))

            screen: modelData
            visible: here || panel.opacity > 0
            color: "transparent"
            WlrLayershell.namespace: "archelon:switcher"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusiveZone: -1
            // No anchors: the compositor puts it in the middle of the screen.
            implicitWidth: Math.max(1, columns * cardW + (columns - 1) * Theme.spacingS + 2 * pad)
            implicitHeight: Math.max(1, rows * cardH + (rows - 1) * Theme.spacingS + 2 * pad)

            Rectangle {
                id: panel
                anchors.fill: parent
                radius: Theme.cornerRadiusL
                color: Theme.withAlpha(Theme.surfaceContainer, 0.9)
                border.color: Theme.withAlpha(Theme.outline, 0.35)
                border.width: 1
                opacity: win.here ? 1 : 0
                scale: win.here ? 1 : 0.96
                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.springMotionDisabled ? 0 : 110
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.springMotionDisabled ? 0 : 140
                        easing.type: Easing.OutCubic
                    }
                }

                Grid {
                    x: win.pad
                    y: win.pad
                    columns: win.columns
                    spacing: Theme.spacingS

                    Repeater {
                        model: win.here || panel.opacity > 0 ? root.windows : []

                        Item {
                            id: card

                            required property var modelData
                            required property int index
                            readonly property var ipc: modelData.lastIpcObject ?? {}
                            readonly property string appClass: String(ipc.class ?? "")
                            readonly property bool minimized: (modelData.workspace?.name ?? ipc.workspace?.name) === "special:minimized"
                            readonly property bool picked: root.current === index
                            // The window's own shape, fitted in the picture's space.
                            readonly property real aspect: (ipc.size?.[0] ?? 16) / Math.max(1, ipc.size?.[1] ?? 10)
                            readonly property real fitW: Math.min(win.shotW, win.shotH * aspect)
                            readonly property real fitH: fitW / aspect
                            readonly property string icon: Paths.getAppIcon(appClass, DesktopEntries.heuristicLookup(Paths.moddedAppId(appClass)))
                                                            || Quickshell.iconPath("application-x-executable", "image-missing")

                            width: win.cardW
                            height: win.cardH

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.cornerRadius + 4
                                color: card.picked ? Theme.withAlpha(Theme.primary, 0.16)
                                     : hover.hovered ? Theme.withAlpha(Theme.surfaceText, 0.06) : "transparent"
                                border.color: card.picked ? Theme.primary : "transparent"
                                border.width: 2
                                Behavior on color {
                                    ColorAnimation {
                                        duration: 90
                                    }
                                }
                            }

                            HoverHandler {
                                id: hover
                            }

                            TapHandler {
                                onTapped: root.pick(card.index)
                            }

                            ClippingRectangle {
                                x: (card.width - card.fitW) / 2
                                y: Theme.spacingS + (win.shotH - card.fitH) / 2
                                width: card.fitW
                                height: card.fitH
                                radius: Theme.cornerRadius
                                color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.9)

                                // Under the picture, and all there is for a minimised window.
                                IconImage {
                                    anchors.centerIn: parent
                                    implicitSize: Math.min(parent.width, parent.height) * 0.4
                                    source: card.icon
                                }

                                ScreencopyView {
                                    anchors.fill: parent
                                    visible: !card.minimized
                                    captureSource: win.here && !card.minimized ? card.modelData.wayland : null
                                    live: true
                                }
                            }

                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: Theme.spacingS + win.shotH + (win.labelH - height) / 2
                                spacing: Theme.spacingS
                                width: Math.min(implicitWidth, card.width - 2 * Theme.spacingS)

                                IconImage {
                                    anchors.verticalCenter: parent.verticalCenter
                                    implicitSize: Theme.fontSizeSmall * 1.5
                                    source: card.icon
                                }

                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, card.width - 2 * Theme.spacingS - Theme.fontSizeSmall * 2)
                                    text: card.modelData.title || card.appClass
                                    elide: Text.ElideRight
                                    wrapMode: Text.NoWrap
                                    maximumLineCount: 1
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: card.picked ? Font.Medium : Font.Normal
                                    color: card.picked ? Theme.surfaceText : Theme.surfaceVariantText
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
