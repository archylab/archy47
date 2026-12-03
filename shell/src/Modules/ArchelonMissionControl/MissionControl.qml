// Mission Control: every window on the workspace in front lifts off and lays itself out
// side by side, over a blurred wallpaper, with your workspaces along the top. Click a
// window to go to it; drag one onto a workspace at the top (or onto + for a new one) to
// move it there; click a workspace to go to it. Esc, a click on the empty space or three
// fingers down put everything back where it was.
//
// Opened by the 3-finger swipe up and Super + Tab (`archelon-shell ipc call hypr
// openOverview`, config/hypr/user/input.lua and binds.lua), and by right-clicking the
// bar's workspaces: it is what `overviewOpen` used to open.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.Common
import qs.DCommon.Common
import qs.Services
import "mc.js" as MC

Scope {
    id: scope

    property bool overviewOpen: false
    // Following three fingers on the touchpad (config/hypr/user/input.lua): while `tracking`
    // the windows sit `fingers` of the way between where they are and laid out.
    property bool tracking: false
    property real fingers: 0

    FileView {
        id: gesture
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/archelon-mission-gesture"
        watchChanges: true
        printErrors: false
        onFileChanged: gesture.reload()
        onLoaded: scope.heard(gesture.text().trim())
    }
    function heard(s) {
        if (s === "open") {
            if (scope.overviewOpen)
                return;
            scope.fingers = 0;
            scope.tracking = true;
            scope.overviewOpen = true;
        } else if (s === "close") {
            if (!scope.overviewOpen)
                return;
            scope.fingers = 1;
            scope.tracking = true;
        } else if (s.startsWith("p ")) {
            if (scope.tracking)
                scope.fingers = Math.max(0, Math.min(1, parseFloat(s.slice(2)) || 0));
        } else if (s.startsWith("end ")) {
            if (!scope.tracking)
                return;
            scope.tracking = false;
            if (s === "end 1")
                scope.settled();
            else
                scope.overviewOpen = false;
        }
    }
    signal settled

    Binding {
        target: HyprlandService
        property: "inOverview"
        value: scope.overviewOpen
    }

    onOverviewOpenChanged: {
        if (overviewOpen) {
            Hyprland.refreshToplevels();
            Hyprland.refreshWorkspaces();
            Hyprland.refreshMonitors();
        }
    }

    Variants {
        model: ShellLayout.realScreens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            readonly property HyprlandMonitor monitor: Hyprland.monitorFor(win.screen)
            readonly property var monitorIpc: monitor?.lastIpcObject ?? null
            readonly property bool focusedHere: Hyprland.focusedMonitor?.id === monitor?.id
            readonly property int activeId: monitor?.activeWorkspace?.id ?? 0
            readonly property bool reduceMotion: SettingsData.reduceMotion

            // 0: windows where they really are; 1: laid out. Everything follows it.
            property real progress: 0
            property bool shown: false
            property string chosen: ""          // a window picked: focused as everything settles
            property string dragging: ""        // the address of the window being dragged
            property var dropTarget: null       // the workspace card under it: {id, name, kind}
            property int selected: -1           // the window picked with the keyboard

            visible: shown
            color: "transparent"
            WlrLayershell.namespace: "archelon:mission-control"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusiveZone: -1
            WlrLayershell.keyboardFocus: scope.overviewOpen && win.focusedHere ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            anchors {
                top: true
                left: true
                right: true
                bottom: true
            }

            Connections {
                target: scope
                function onOverviewOpenChanged() {
                    if (scope.overviewOpen) {
                        win.chosen = "";
                        win.selected = -1;
                        win.shown = true;
                        // Let the fresh window list land first, so nothing jumps mid-flight;
                        // under the fingers, they set the pace instead.
                        if (!scope.tracking)
                            settle.restart();
                        Qt.callLater(() => keys.forceActiveFocus());
                    } else {
                        settle.stop();
                        if (win.chosen !== "")
                            HyprlandService.focusWindow(win.chosen);
                        if (win.progress === 0)
                            win.shown = false;   // swiped all the way back already
                        win.progress = 0;
                    }
                }
            }
            Connections {
                target: scope
                function onFingersChanged() {
                    if (scope.tracking)
                        win.progress = scope.fingers;
                }
                function onSettled() {
                    win.progress = 1;
                }
            }
            Timer {
                id: settle
                interval: 90
                onTriggered: win.progress = 1
            }
            // Straight under the fingers; on its own, a soft glide (the shorter for having
            // less of the way to go after a swipe).
            Behavior on progress {
                enabled: !scope.tracking
                NumberAnimation {
                    duration: win.reduceMotion ? 0 : (scope.overviewOpen ? 460 : 340)
                    easing.type: scope.overviewOpen ? Easing.OutQuint : Easing.OutCubic
                }
            }
            onProgressChanged: if (progress === 0 && !scope.overviewOpen) win.shown = false

            function close(address) {
                win.chosen = address || "";
                scope.overviewOpen = false;
            }

            // ---- what there is --------------------------------------------------------
            readonly property real originX: monitorIpc?.x ?? 0
            readonly property real originY: monitorIpc?.y ?? 0

            function windowsOf(id) {
                // Which workspace a window is on comes from Hyprland's events (always current);
                // its place and size from the last `hyprctl clients`, refreshed on opening.
                return (Hyprland.toplevels?.values ?? []).filter(t => {
                    const o = t.lastIpcObject;
                    const wsId = t.workspace?.id ?? o?.workspace?.id;
                    return o && wsId === id && o.mapped !== false && o.hidden !== true && o.at && o.size;
                }).sort((a, b) => (a.address > b.address ? 1 : -1));
            }
            function rectOf(t) {
                const o = t.lastIpcObject;
                return { x: o.at[0] - win.originX, y: o.at[1] - win.originY, w: o.size[0], h: o.size[1] };
            }

            readonly property var windows: scope.overviewOpen || win.shown ? win.windowsOf(win.activeId) : []
            readonly property var workspaces: {
                const list = (Hyprland.workspaces?.values ?? []).filter(ws => ws.id > 0 && (!ws.monitor || ws.monitor.id === win.monitor?.id)).map(ws => ws.id);
                return list.sort((a, b) => a - b);
            }

            // Where each window goes: below the workspaces, inside the screen's margins.
            readonly property real stripH: Math.round(win.height * 0.115) + 44
            readonly property var slots: MC.layout(win.windows.map(t => win.rectOf(t)), {
                x: 64,
                y: win.stripH + 36,
                w: win.width - 128,
                h: win.height - win.stripH - 36 - 72
            }, 36, 0.78)

            // ---- the backdrop: your wallpaper, blurred and dimmed ---------------------
            readonly property string wallpaper: SessionData.getMonitorWallpaper(win.screen?.name ?? "") || SessionData.wallpaperPath || ""
            readonly property bool wallpaperIsColor: wallpaper.startsWith("#")

            Item {
                anchors.fill: parent
                opacity: win.progress

                Rectangle {
                    anchors.fill: parent
                    color: win.wallpaperIsColor ? win.wallpaper : "#101012"
                }
                Image {
                    id: wall
                    anchors.fill: parent
                    visible: false
                    source: win.wallpaperIsColor || !win.wallpaper ? "" : "file://" + win.wallpaper
                    sourceSize: Qt.size(Math.round(win.width / 2), Math.round(win.height / 2))
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                MultiEffect {
                    anchors.fill: parent
                    source: wall
                    visible: wall.status === Image.Ready
                    blurEnabled: true
                    blur: 1
                    blurMax: 48
                    brightness: -0.12
                }
                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, 0.18)
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: win.close("")
                }
            }

            // ---- the workspaces, along the top ----------------------------------------
            component Card: Item {
                id: card
                required property string kind         // "home", "workspace", "new"
                property int wsId: 0
                property string label: ""
                readonly property bool current: kind === "workspace" ? wsId === win.activeId : kind === "home" && win.monitor?.activeWorkspace?.name === "desktop"
                readonly property bool target: win.dragging !== "" && win.dropTarget === card
                readonly property bool accepts: kind !== "home"

                width: Math.round(win.height * 0.115 * win.width / win.height)
                height: Math.round(win.height * 0.115) + 22

                Rectangle {
                    id: frame
                    width: parent.width
                    height: parent.height - 22
                    radius: 10
                    color: "transparent"
                    border.width: card.target ? 3 : card.current ? 2 : 1
                    border.color: card.target ? Theme.primary : card.current ? Qt.rgba(1, 1, 1, 0.85) : Qt.rgba(1, 1, 1, 0.16)
                    scale: card.target ? 1.06 : hover.containsMouse ? 1.03 : 1
                    z: 2
                    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    ClippingRectangle {
                        anchors.fill: parent
                        anchors.margins: frame.border.width
                        radius: frame.radius - frame.border.width
                        color: card.kind === "new" ? Qt.rgba(1, 1, 1, 0.08) : (win.wallpaperIsColor ? win.wallpaper : "#202024")
                        z: -1

                        Image {
                            anchors.fill: parent
                            visible: card.kind !== "new"
                            source: wall.source
                            sourceSize: Qt.size(card.width * 2, card.height * 2)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                        // Its windows, small, where they are on it.
                        Repeater {
                            id: mini
                            model: card.kind === "workspace" && win.shown ? win.windowsOf(card.wsId) : []
                            // The same tidy layout as the big one, in small.
                            readonly property var slots: MC.layout((model || []).map(t => win.rectOf(t)), {
                                x: win.width * 0.07,
                                y: win.height * 0.09,
                                w: win.width * 0.86,
                                h: win.height * 0.82
                            }, 70, 0.78)
                            ScreencopyView {
                                required property var modelData
                                required property int index
                                readonly property var r: mini.slots[index] ?? win.rectOf(modelData)
                                readonly property real k: frame.width / win.width
                                x: r.x * k
                                y: r.y * k
                                width: r.w * k
                                height: r.h * k
                                captureSource: win.shown ? modelData.wayland : null
                                live: false
                                visible: win.dragging !== (modelData.address ?? "")
                            }
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: card.kind === "new"
                            text: "add"
                            font.family: Fonts.icons
                            font.pixelSize: 30
                            color: Qt.rgba(1, 1, 1, 0.8)
                        }
                    }
                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.go()
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    text: card.label
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: card.current ? Font.DemiBold : Font.Medium
                    color: Qt.rgba(1, 1, 1, card.current ? 0.95 : 0.7)
                }

                function go() {
                    if (card.kind === "home")
                        HyprlandService.focusWorkspace("name:desktop");
                    else if (card.kind === "new")
                        HyprlandService.focusWorkspace(MC.newWorkspaceId(win.workspaces));
                    else
                        HyprlandService.focusWorkspace(card.wsId);
                    win.close("");
                }
                function take(address) {
                    if (card.kind === "home")
                        return;
                    const id = card.kind === "new" ? MC.newWorkspaceId(win.workspaces) : card.wsId;
                    HyprlandService.moveToWorkspace(id, address, false);
                    Qt.callLater(() => {
                        Hyprland.refreshToplevels();
                        Hyprland.refreshWorkspaces();
                    });
                }
            }

            Row {
                id: strip
                anchors.horizontalCenter: parent.horizontalCenter
                y: 24 - (1 - win.progress) * (win.stripH + 24)
                opacity: win.progress
                spacing: 18

                Card {
                    kind: "home"
                    label: "Home"
                }
                Repeater {
                    model: win.workspaces
                    Card {
                        required property int modelData
                        kind: "workspace"
                        wsId: modelData
                        label: String(index + 1)
                        required property int index
                    }
                }
                Card {
                    kind: "new"
                    label: "New"
                }
            }

            function cardAt(px, py) {
                for (let i = 0; i < strip.children.length; i++) {
                    const c = strip.children[i];
                    if (!c || c.kind === undefined || !c.accepts)
                        continue;
                    const p = c.mapFromItem(win.contentItem, px, py);
                    if (p.x >= -6 && p.y >= -6 && p.x <= c.width + 6 && p.y <= c.height + 6)
                        return c;
                }
                return null;
            }

            // ---- the windows -------------------------------------------------------------
            Repeater {
                model: win.windows

                Item {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property string address: modelData.address ?? ""
                    readonly property var from: win.rectOf(modelData)
                    property var to: win.slots[index] ?? from
                    // The laid-out place moves smoothly when the others come and go.
                    property real tx: to.x
                    property real ty: to.y
                    property real tw: to.w
                    property real th: to.h
                    Behavior on tx { enabled: win.progress === 1; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                    Behavior on ty { enabled: win.progress === 1; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                    Behavior on tw { enabled: win.progress === 1; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                    Behavior on th { enabled: win.progress === 1; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                    readonly property var at: MC.mix(from, { x: tx, y: ty, w: tw, h: th }, win.progress)
                    readonly property bool held: win.dragging === address
                    property point grab: Qt.point(0, 0)
                    property point pointer: Qt.point(0, 0)
                    // Dragged: under the pointer, shrinking to a thumbnail over the workspaces.
                    readonly property real dragScale: held ? Math.max(0.25, Math.min(1, (pointer.y - win.stripH) / 260 + 0.25)) : 1

                    x: held ? pointer.x - grab.x * dragScale : at.x
                    y: held ? pointer.y - grab.y * dragScale : at.y
                    width: held ? at.w * dragScale : at.w
                    height: held ? at.h * dragScale : at.h
                    z: held ? 10 : (tile.address === win.chosen ? 5 : 1)

                    ClippingRectangle {
                        anchors.fill: parent
                        radius: 10
                        color: "transparent"
                        ScreencopyView {
                            anchors.fill: parent
                            captureSource: win.shown ? tile.modelData.wayland : null
                            live: true
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -3
                        radius: 13
                        color: "transparent"
                        border.width: 3
                        border.color: Theme.primary
                        opacity: ((mouse.containsMouse || win.selected === tile.index) && !tile.held && win.progress === 1) ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                    }
                    // The window's title, under it, on hover.
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.bottom
                        anchors.topMargin: 10
                        width: Math.min(title.implicitWidth + 24, Math.max(160, tile.width))
                        height: 26
                        radius: 13
                        color: Qt.rgba(0, 0, 0, 0.55)
                        opacity: (mouse.containsMouse || win.selected === tile.index) && !tile.held && win.progress === 1 ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Text {
                            id: title
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, parent.width - 24)
                            elide: Text.ElideRight
                            text: tile.modelData.title || tile.modelData.lastIpcObject?.class || ""
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: "white"
                        }
                    }

                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: tile.held ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                        property point start
                        onPressed: event => {
                            start = Qt.point(event.x, event.y);
                            tile.grab = Qt.point(event.x, event.y);
                        }
                        onPositionChanged: event => {
                            if (!pressed)
                                return;
                            const p = mapToItem(win.contentItem, event.x, event.y);
                            if (!tile.held && Math.hypot(event.x - start.x, event.y - start.y) > 8)
                                win.dragging = tile.address;
                            if (tile.held) {
                                tile.pointer = p;
                                win.dropTarget = win.cardAt(p.x, p.y);
                            }
                        }
                        onReleased: {
                            if (tile.held) {
                                const target = win.dropTarget;
                                win.dragging = "";
                                win.dropTarget = null;
                                if (target)
                                    target.take(tile.address);
                            } else if (win.progress > 0.5) {
                                win.close(tile.address);
                            }
                        }
                    }
                }
            }

            // Nothing on this workspace.
            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: win.stripH / 2
                visible: win.windows.length === 0
                opacity: win.progress * 0.7
                text: "No windows here"
                font.family: Theme.fontFamily
                font.pixelSize: 16
                color: "white"
            }

            FocusScope {
                id: keys
                anchors.fill: parent
                focus: scope.overviewOpen
                // Arrows pick a window (the nearest that way), Enter or Space goes to it,
                // Tab steps through them, 1..9 go to that workspace, Esc puts it all back.
                Keys.onPressed: event => {
                    const n = win.windows.length;
                    if (event.key === Qt.Key_Escape) {
                        win.close("");
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        win.close(win.selected >= 0 && win.selected < n ? (win.windows[win.selected].address ?? "") : "");
                    } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                        if (n > 0)
                            win.selected = ((win.selected < 0 ? -1 : win.selected) + (event.key === Qt.Key_Backtab ? n - 1 : 1)) % n;
                    } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right || event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                        win.selected = MC.nearest(win.slots, win.selected, event.key === Qt.Key_Left ? "left" : event.key === Qt.Key_Right ? "right" : event.key === Qt.Key_Up ? "up" : "down");
                    } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                        const id = win.workspaces[event.key - Qt.Key_1];
                        if (id !== undefined) {
                            HyprlandService.focusWorkspace(id);
                            win.close("");
                        }
                    } else {
                        return;
                    }
                    event.accepted = true;
                }
            }
        }
    }
}
