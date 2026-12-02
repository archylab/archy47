// The capture toolbar over a screen, as on a Mac (Cmd + Shift + 5): six ways to capture,
// a screenshot or a recording of the entire screen, a window, or a selection. A
// selection is drawn, moved and resized before Capture / Record (or a double-click in
// it); a window is taken by clicking it; the screen by clicking anywhere or the button.
// Enter does it, Esc closes, Left/Right (Tab) change the mode.
// Plain QtQuick: CaptureOverlay.qml fills it on the focused screen; tests/dialogs-preview
// draws it. Coordinates are the screen's own.
import QtQuick

FocusScope {
    id: view

    property var ui: ({})
    property string modeId: "record-selection"   // {shot,record}-{screen,window,selection}
    property var windows: []                      // [{ x, y, w, h }], topmost first
    // The selection.
    property real sx: 0
    property real sy: 0
    property real sw: 0
    property real sh: 0
    property int hovered: -1                      // the window under the pointer
    property string tip: ""                       // the toolbar button under the pointer

    signal modePicked(string id)
    signal chosen(string kind, real x, real y, real w, real h)
    signal selectionMoved()
    signal closeRequested()

    readonly property var modes: [
        { id: "shot-screen", kind: "shot", what: "screen", icon: "desktop_windows", label: "Capture entire screen" },
        { id: "shot-window", kind: "shot", what: "window", icon: "web_asset", label: "Capture selected window" },
        { id: "shot-selection", kind: "shot", what: "selection", icon: "crop_free", label: "Capture selected portion" },
        { id: "record-screen", kind: "record", what: "screen", icon: "desktop_windows", label: "Record entire screen" },
        { id: "record-window", kind: "record", what: "window", icon: "web_asset", label: "Record selected window" },
        { id: "record-selection", kind: "record", what: "selection", icon: "crop_free", label: "Record selected portion" }
    ]
    readonly property var mode: modes.find(m => m.id === modeId) ?? modes[5]
    readonly property color shade: Qt.rgba(0, 0, 0, 0.4)
    readonly property int minSize: 8

    focus: true

    // A selection to start from (the last one, if it still fits), else the middle half.
    // The window may not have its size yet when it opens: then it waits for it.
    property var pendingReset: undefined
    function reset(last) {
        hovered = -1;
        tip = "";
        if (width <= 0 || height <= 0) {
            pendingReset = last ?? null;
            return;
        }
        pendingReset = undefined;
        if (last && last.w >= minSize && last.h >= minSize && last.x + last.w <= width && last.y + last.h <= height) {
            sx = last.x; sy = last.y; sw = last.w; sh = last.h;
        } else {
            sw = Math.round(width / 2); sh = Math.round(height / 2);
            sx = Math.round((width - sw) / 2); sy = Math.round((height - sh) / 2);
        }
    }
    onWidthChanged: if (pendingReset !== undefined) reset(pendingReset)
    onHeightChanged: if (pendingReset !== undefined) reset(pendingReset)
    function windowAt(px, py) {
        return windows.findIndex(w => px >= w.x && px < w.x + w.w && py >= w.y && py < w.y + w.h);
    }
    function inSelection(px, py) {
        return px > sx && px < sx + sw && py > sy && py < sy + sh;
    }
    // Capture / Record in the current mode; a window needs `index` (or the one hovered).
    function go(index) {
        if (mode.what === "screen") {
            chosen(mode.kind, 0, 0, width, height);
        } else if (mode.what === "window") {
            const w = windows[index ?? hovered];
            if (!w)
                return;
            // Only what's on this screen.
            const x0 = Math.max(0, w.x), y0 = Math.max(0, w.y);
            chosen(mode.kind, x0, y0, Math.min(width, w.x + w.w) - x0, Math.min(height, w.y + w.h) - y0);
        } else {
            chosen(mode.kind, sx, sy, sw, sh);
        }
    }
    function step(delta) {
        const i = modes.findIndex(m => m.id === mode.id);
        modePicked(modes[(i + delta + modes.length) % modes.length].id);
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape)
            view.closeRequested();
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
            view.go();
        else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab)
            view.step(-1);
        else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab)
            view.step(1);
        else
            return;
        event.accepted = true;
    }

    component ToolButton: Rectangle {
        id: tb
        property var ui: ({})
        property string icon: ""
        property string tip: ""
        property bool active: false
        property bool rec: false
        readonly property bool hovered: tbMouse.containsMouse
        signal clicked()
        width: 40
        height: 36
        radius: ui.radius
        color: active ? Qt.rgba(ui.accent.r, ui.accent.g, ui.accent.b, 0.22)
             : hovered ? Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.08) : "transparent"
        Text {
            anchors.centerIn: parent
            text: tb.icon
            font.family: tb.ui.iconFont
            font.pixelSize: 22
            color: tb.active ? tb.ui.accent : tb.ui.text
        }
        // Recording modes: a red dot on the icon.
        Rectangle {
            visible: tb.rec
            width: 10
            height: 10
            radius: 5
            x: parent.width - 14
            y: parent.height - 14
            color: "#e5484d"
            border.width: 2
            border.color: tb.ui.surface
        }
        MouseArea {
            id: tbMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: tb.clicked()
        }
    }
    component Divider: Rectangle {
        property var ui: ({})
        width: 1
        height: 26
        color: Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.16)
    }

    // Entire screen: a light veil and the screen's outline; a click anywhere takes it.
    Rectangle {
        anchors.fill: parent
        visible: view.mode.what === "screen"
        color: Qt.rgba(view.ui.accent.r, view.ui.accent.g, view.ui.accent.b, 0.06)
        border.width: 2
        border.color: view.ui.accent
    }

    // Window: the screen shaded, the window under the pointer lit.
    Item {
        anchors.fill: parent
        visible: view.mode.what === "window"
        Rectangle { anchors.fill: parent; color: view.shade }
        Rectangle {
            readonly property var w: view.windows[view.hovered] ?? null
            visible: w !== null
            x: w?.x ?? 0
            y: w?.y ?? 0
            width: w?.w ?? 0
            height: w?.h ?? 0
            color: Qt.rgba(view.ui.accent.r, view.ui.accent.g, view.ui.accent.b, 0.22)
            border.width: 2
            border.color: view.ui.accent
        }
    }

    // Selection: shaded around it, an outline with handles, its size by it.
    Item {
        anchors.fill: parent
        visible: view.mode.what === "selection"
        Rectangle { x: 0; y: 0; width: parent.width; height: view.sy; color: view.shade }
        Rectangle { x: 0; y: view.sy + view.sh; width: parent.width; height: parent.height - view.sy - view.sh; color: view.shade }
        Rectangle { x: 0; y: view.sy; width: view.sx; height: view.sh; color: view.shade }
        Rectangle { x: view.sx + view.sw; y: view.sy; width: parent.width - view.sx - view.sw; height: view.sh; color: view.shade }
        Rectangle {
            x: view.sx - 1
            y: view.sy - 1
            width: view.sw + 2
            height: view.sh + 2
            color: "transparent"
            border.width: 1
            border.color: "white"
        }
        Repeater {
            model: [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [1, 0.5], [0, 1], [0.5, 1], [1, 1]]
            Rectangle {
                required property var modelData
                width: 9
                height: 9
                radius: 4.5
                x: view.sx + view.sw * modelData[0] - 4.5
                y: view.sy + view.sh * modelData[1] - 4.5
                color: "white"
                border.width: 1
                border.color: Qt.rgba(0, 0, 0, 0.5)
            }
        }
        Rectangle {
            readonly property bool above: view.sy > height + 10
            x: Math.max(4, Math.min(view.width - width - 4, view.sx + (view.sw - width) / 2))
            y: above ? view.sy - height - 10 : view.sy + 10
            width: sizeText.implicitWidth + 14
            height: sizeText.implicitHeight + 6
            radius: view.ui.radius
            color: Qt.rgba(0, 0, 0, 0.65)
            Text {
                id: sizeText
                anchors.centerIn: parent
                text: Math.round(view.sw) + " × " + Math.round(view.sh)
                color: "white"
                font.family: view.ui.mono
                font.pixelSize: 12
            }
        }
    }

    // The pointer: draw / move / resize the selection, pick a window, or take the screen.
    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        readonly property int grab: 10
        property string drag: ""        // "new", "move", or the edges held: "l", "tr", ...
        property real px: 0
        property real py: 0
        property var start: null

        function edgesAt(x, y) {
            const g = grab;
            if (x < view.sx - g || x > view.sx + view.sw + g || y < view.sy - g || y > view.sy + view.sh + g)
                return "";
            let e = "";
            if (Math.abs(y - view.sy) < g) e += "t";
            else if (Math.abs(y - view.sy - view.sh) < g) e += "b";
            if (Math.abs(x - view.sx) < g) e += "l";
            else if (Math.abs(x - view.sx - view.sw) < g) e += "r";
            return e;
        }
        cursorShape: {
            if (view.mode.what !== "selection")
                return Qt.PointingHandCursor;
            const e = drag && drag !== "new" ? drag : edgesAt(mouseX, mouseY);
            if (e === "move") return Qt.ClosedHandCursor;
            if (e === "tl" || e === "br") return Qt.SizeFDiagCursor;
            if (e === "tr" || e === "bl") return Qt.SizeBDiagCursor;
            if (e === "l" || e === "r") return Qt.SizeHorCursor;
            if (e === "t" || e === "b") return Qt.SizeVerCursor;
            return view.inSelection(mouseX, mouseY) ? Qt.OpenHandCursor : Qt.CrossCursor;
        }

        onPressed: mouse => {
            if (view.mode.what !== "selection")
                return;
            px = mouse.x;
            py = mouse.y;
            start = { x: view.sx, y: view.sy, w: view.sw, h: view.sh };
            const e = edgesAt(mouse.x, mouse.y);
            drag = e ? e : view.inSelection(mouse.x, mouse.y) ? "move" : "new";
        }
        onPositionChanged: mouse => {
            if (view.mode.what === "window") {
                view.hovered = view.windowAt(mouse.x, mouse.y);
                return;
            }
            if (!pressed || !drag || !start)
                return;
            const W = view.width, H = view.height;
            const mx = Math.max(0, Math.min(W, mouse.x)), my = Math.max(0, Math.min(H, mouse.y));
            if (drag === "new") {
                // Only once it's a drag: a click keeps the selection there was.
                if (Math.abs(mx - px) < view.minSize && Math.abs(my - py) < view.minSize)
                    return;
                view.sx = Math.min(px, mx); view.sy = Math.min(py, my);
                view.sw = Math.max(view.minSize, Math.abs(mx - px)); view.sh = Math.max(view.minSize, Math.abs(my - py));
            } else if (drag === "move") {
                view.sx = Math.max(0, Math.min(W - start.w, start.x + mx - px));
                view.sy = Math.max(0, Math.min(H - start.h, start.y + my - py));
            } else {
                let l = start.x, t = start.y, r = start.x + start.w, b = start.y + start.h;
                if (drag.includes("l")) l = Math.min(mx, r - view.minSize);
                if (drag.includes("r")) r = Math.max(mx, l + view.minSize);
                if (drag.includes("t")) t = Math.min(my, b - view.minSize);
                if (drag.includes("b")) b = Math.max(my, t + view.minSize);
                view.sx = l; view.sy = t; view.sw = r - l; view.sh = b - t;
            }
        }
        onReleased: {
            const moved = drag !== "";
            drag = "";
            start = null;
            if (moved && view.mode.what === "selection")
                view.selectionMoved();
        }
        onClicked: mouse => {
            if (view.mode.what === "screen")
                view.go();
            else if (view.mode.what === "window")
                view.go(view.windowAt(mouse.x, mouse.y));
        }
        onDoubleClicked: mouse => {
            if (view.mode.what === "selection" && view.inSelection(mouse.x, mouse.y))
                view.go();
        }
    }

    // The toolbar, at the bottom of the screen.
    Rectangle {
        id: bar
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 72
        width: row.implicitWidth + 16
        height: 52
        radius: view.ui.radius
        color: Qt.rgba(view.ui.surface.r, view.ui.surface.g, view.ui.surface.b, view.ui.alpha ?? 1)
        border.width: 1
        border.color: Qt.rgba(view.ui.accent.r, view.ui.accent.g, view.ui.accent.b, 0.55)

        // Clicks on the toolbar stay on it.
        MouseArea { anchors.fill: parent; hoverEnabled: true }

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 4

            ToolButton {
                ui: view.ui
                icon: "close"
                tip: "Close (Esc)"
                onHoveredChanged: view.tip = hovered ? tip : ""
                onClicked: view.closeRequested()
            }
            Divider { ui: view.ui; anchors.verticalCenter: parent.verticalCenter }
            Repeater {
                model: view.modes.slice(0, 3)
                ToolButton {
                    required property var modelData
                    ui: view.ui
                    icon: modelData.icon
                    tip: modelData.label
                    active: view.mode.id === modelData.id
                    onHoveredChanged: view.tip = hovered ? tip : ""
                    onClicked: view.modePicked(modelData.id)
                }
            }
            Divider { ui: view.ui; anchors.verticalCenter: parent.verticalCenter }
            Repeater {
                model: view.modes.slice(3)
                ToolButton {
                    required property var modelData
                    ui: view.ui
                    icon: modelData.icon
                    tip: modelData.label
                    rec: true
                    active: view.mode.id === modelData.id
                    onHoveredChanged: view.tip = hovered ? tip : ""
                    onClicked: view.modePicked(modelData.id)
                }
            }
            Divider { ui: view.ui; anchors.verticalCenter: parent.verticalCenter }
            // What to do now, in words, and the button that does it.
            // (Fixed widths: the buttons stay put when the mode changes.)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 196
                horizontalAlignment: Text.AlignRight
                rightPadding: 6
                elide: Text.ElideLeft
                text: view.mode.what === "window" ? (view.windows.length ? "Click a window" : "No windows on this screen")
                    : view.mode.what === "screen" ? "Click anywhere, or"
                    : "Drag to select, then"
                color: view.ui.muted
                font.family: view.ui.font
                font.pixelSize: 13
            }
            Rectangle {
                // A window is taken by clicking it; the button waits.
                enabled: view.mode.what !== "window"
                opacity: enabled ? 1 : 0.35
                anchors.verticalCenter: parent.verticalCenter
                width: 92
                height: 36
                radius: view.ui.radius
                color: actionMouse.pressed ? Qt.darker(view.ui.accent, 1.2) : view.ui.accent
                Text {
                    id: actionText
                    anchors.centerIn: parent
                    text: view.mode.kind === "record" ? "Record" : "Capture"
                    color: view.ui.onAccent
                    font.family: view.ui.font
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: actionMouse
                    anchors.fill: parent
                    onClicked: view.go()
                }
            }
            Item { width: 2; height: 1 }
        }
    }

    // The name of the button under the pointer, just above the toolbar.
    Rectangle {
        visible: view.tip !== ""
        anchors.horizontalCenter: bar.horizontalCenter
        anchors.bottom: bar.top
        anchors.bottomMargin: 8
        width: tipText.implicitWidth + 16
        height: tipText.implicitHeight + 8
        radius: view.ui.radius
        color: Qt.rgba(0, 0, 0, 0.75)
        Text {
            id: tipText
            anchors.centerIn: parent
            text: view.tip
            color: "white"
            font.family: view.ui.font
            font.pixelSize: 12
        }
    }
}
