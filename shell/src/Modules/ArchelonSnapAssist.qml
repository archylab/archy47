// Archelon Snap Assist, on the Classic desktop (Hyprland's user/classic.lua).
// Snap a window to a side or a corner and the part of the screen still empty fills with
// your other windows; pick one and it snaps there, and the next empty part is offered in
// turn. Esc, or a click anywhere else, and it goes away. The titlebar plugin
// (archelon-titlebars) works out the empty part after each snap and calls:
//
//   archelon-shell ipc call snapassist offer <zone> <monitor> <x> <y> <w> <h> <snapped>
//   archelon-shell ipc call snapassist hide
//
// x y w h: the empty part, in Hyprland's global layout; snapped: the addresses (0x...,
// comma-separated) already snapped there, which aren't offered.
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
    property string zone: ""
    property string monitorName: ""
    property rect area: Qt.rect(0, 0, 0, 0)
    property var leaveOut: []
    property int workspaceId: -1

    function bare(a) {
        return String(a ?? "").toLowerCase().replace(/^0x/, "");
    }

    // The windows to offer: on that monitor's workspace in front, or minimised to the
    // Dock; not the shell's own, and not the ones already snapped there.
    readonly property var candidates: {
        if (!open || !CompositorService.isHyprland)
            return [];
        void Hyprland.toplevels?.values;
        return (Hyprland.toplevels?.values ?? []).filter(h => {
            const ipc = h.lastIpcObject ?? {};
            const ws = h.workspace?.name ?? ipc.workspace?.name ?? "";
            const wsId = h.workspace?.id ?? ipc.workspace?.id ?? -999;
            const cls = String(ipc.class ?? "");
            if (!h.wayland || leaveOut.includes(bare(h.address)))
                return false;
            if (cls === "org.quickshell" || cls.startsWith("archelon"))
                return false;
            return ws === "special:minimized" || wsId === workspaceId;
        });
    }

    function offer(zone, monitor, x, y, w, h, snapped) {
        if (!CompositorService.isHyprland)
            return "ERROR: Hyprland only";
        const mon = (Hyprland.monitors?.values ?? []).find(m => m.name === monitor);
        if (!mon || !(w > 0 && h > 0))
            return "ERROR: no such monitor or area";
        Hyprland.refreshToplevels();
        root.zone = zone;
        root.monitorName = monitor;
        root.area = Qt.rect(x, y, w, h);
        root.leaveOut = String(snapped ?? "").split(",").map(bare).filter(a => a !== "");
        root.workspaceId = mon.activeWorkspace?.id ?? -1;
        root.open = true;
        // Nothing else open: nothing to offer.
        Qt.callLater(() => {
            if (root.candidates.length === 0)
                root.open = false;
        });
        return "OK";
    }

    function hide() {
        root.open = false;
    }

    function pick(h) {
        const a = bare(h?.address);
        root.open = false;
        if (/^[0-9a-f]+$/.test(a) && /^[a-z_]+$/.test(root.zone))
            Quickshell.execDetached(["hyprctl", "eval", `require("user.classic").assist("0x${a}", "${root.zone}")`]);
    }

    // The workspace in front changed under it: what it offered no longer fits.
    Connections {
        target: CompositorService.isHyprland ? Hyprland : null
        function onFocusedWorkspaceChanged() {
            if (root.open && (Hyprland.focusedWorkspace?.id ?? -1) !== root.workspaceId)
                root.open = false;
        }
    }

    IpcHandler {
        function offer(zone: string, monitor: string, x: int, y: int, w: int, h: int, snapped: string): string {
            return root.offer(zone, monitor, x, y, w, h, snapped);
        }

        function hide(): string {
            root.hide();
            return "OK";
        }

        target: "snapassist"
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win

            required property var modelData
            readonly property bool here: root.open && root.candidates.length > 0 && modelData.name === root.monitorName
            property int current: 0

            screen: modelData
            visible: here || panel.opacity > 0
            color: "transparent"
            WlrLayershell.namespace: "archelon:snap-assist"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: here ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            exclusiveZone: -1
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            onHereChanged: if (here) {
                current = 0;
                keys.forceActiveFocus();
            }

            // Where to put the cards: as many columns as make them biggest.
            readonly property int count: root.candidates.length
            readonly property real pad: Theme.spacingL
            readonly property real labelH: Theme.fontSizeSmall * 2.2
            readonly property int columns: {
                const W = panel.width - 2 * pad, H = panel.height - 2 * pad;
                let best = 1, bestSize = 0;
                for (let c = 1; c <= Math.max(1, count); c++) {
                    const r = Math.ceil(count / c);
                    const cw = (W - (c - 1) * pad) / c;
                    const ch = (H - (r - 1) * pad) / r - labelH;
                    const size = Math.min(cw, ch * 16 / 10);
                    if (size > bestSize) {
                        bestSize = size;
                        best = c;
                    }
                }
                return best;
            }
            readonly property int rows: Math.max(1, Math.ceil(count / columns))
            readonly property real cardW: Math.max(40, (panel.width - 2 * pad - (columns - 1) * pad) / columns)
            readonly property real cardH: Math.max(40, (panel.height - 2 * pad - (rows - 1) * pad) / rows)

            // Anywhere else: away.
            MouseArea {
                anchors.fill: parent
                enabled: win.here
                onClicked: root.hide()
            }

            Item {
                id: keys
                focus: true
                Keys.onEscapePressed: root.hide()
                Keys.onReturnPressed: root.pick(root.candidates[win.current])
                Keys.onEnterPressed: root.pick(root.candidates[win.current])
                Keys.onSpacePressed: root.pick(root.candidates[win.current])
                Keys.onLeftPressed: win.current = Math.max(0, win.current - 1)
                Keys.onRightPressed: win.current = Math.min(win.count - 1, win.current + 1)
                Keys.onUpPressed: win.current = Math.max(0, win.current - win.columns)
                Keys.onDownPressed: win.current = Math.min(win.count - 1, win.current + win.columns)
                Keys.onTabPressed: win.current = (win.current + 1) % Math.max(1, win.count)
                Keys.onBacktabPressed: win.current = (win.current - 1 + win.count) % Math.max(1, win.count)
            }

            Rectangle {
                id: panel
                x: root.area.x - win.modelData.x
                y: root.area.y - win.modelData.y
                width: root.area.width
                height: root.area.height
                radius: Theme.cornerRadiusL
                color: Theme.withAlpha(Theme.surfaceContainer, 0.88)
                border.color: Theme.withAlpha(Theme.outline, 0.35)
                border.width: 1
                opacity: win.here ? 1 : 0
                scale: win.here ? 1 : 0.97
                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.springMotionDisabled ? 0 : 140
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.springMotionDisabled ? 0 : 160
                        easing.type: Easing.OutCubic
                    }
                }

                // Clicks on the panel between cards don't dismiss.
                MouseArea {
                    anchors.fill: parent
                }

                Grid {
                    x: win.pad
                    y: win.pad
                    columns: win.columns
                    spacing: win.pad

                    Repeater {
                        model: win.here || panel.opacity > 0 ? root.candidates : []

                        Item {
                            id: card

                            required property var modelData
                            required property int index
                            readonly property var ipc: modelData.lastIpcObject ?? {}
                            readonly property bool minimized: (modelData.workspace?.name ?? ipc.workspace?.name) === "special:minimized"
                            readonly property bool lit: hover.hovered || win.current === index
                            readonly property real shotH: win.cardH - win.labelH
                            // The window's own shape, fitted in the card.
                            readonly property real aspect: (ipc.size?.[0] ?? 16) / Math.max(1, ipc.size?.[1] ?? 10)
                            readonly property real fitW: Math.min(win.cardW, shotH * aspect)
                            readonly property real fitH: fitW / aspect

                            width: win.cardW
                            height: win.cardH

                            HoverHandler {
                                id: hover
                                onHoveredChanged: if (hovered)
                                    win.current = card.index
                            }

                            TapHandler {
                                onTapped: root.pick(card.modelData)
                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: (card.shotH - card.fitH) / 2
                                width: card.fitW + 8
                                height: card.fitH + 8
                                x: (card.width - width) / 2
                                radius: Theme.cornerRadius + 4
                                color: "transparent"
                                border.color: Theme.primary
                                border.width: 2
                                opacity: card.lit ? 1 : 0
                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: 100
                                    }
                                }
                            }

                            ClippingRectangle {
                                x: (card.width - card.fitW) / 2
                                y: (card.shotH - card.fitH) / 2 + 4
                                width: card.fitW
                                height: card.fitH
                                radius: Theme.cornerRadius
                                color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.9)

                                // A minimised window has nothing on screen to copy: its icon.
                                IconImage {
                                    anchors.centerIn: parent
                                    implicitSize: Math.min(parent.width, parent.height) * 0.3
                                    source: Paths.getAppIcon(card.ipc.class ?? "", DesktopEntries.heuristicLookup(Paths.moddedAppId(card.ipc.class ?? "")))
                                            || Quickshell.iconPath("application-x-executable", "image-missing")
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
                                y: card.shotH + 6
                                spacing: Theme.spacingS
                                width: Math.min(implicitWidth, card.width)

                                IconImage {
                                    anchors.verticalCenter: parent.verticalCenter
                                    implicitSize: Theme.fontSizeSmall * 1.4
                                    source: Paths.getAppIcon(card.ipc.class ?? "", DesktopEntries.heuristicLookup(Paths.moddedAppId(card.ipc.class ?? "")))
                                            || Quickshell.iconPath("application-x-executable", "image-missing")
                                }

                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, card.width - Theme.fontSizeSmall * 2)
                                    text: card.modelData.title || card.ipc.class || ""
                                    elide: Text.ElideRight
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: card.lit ? Theme.surfaceText : Theme.surfaceVariantText
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
