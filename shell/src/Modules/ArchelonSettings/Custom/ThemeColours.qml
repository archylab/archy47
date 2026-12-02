// Appearance › Colour: the accent colour for the whole desktop (shell, window borders,
// apps, terminal, editors). Click a colour, take it from the wallpaper, or type your own
// #hex. Everything goes through `archelon-theme` (controller key cmd:theme, which reads
// the current one from matugenSeedColor and `archelon-theme list`).
import QtQuick
import "parts"

Column {
    id: colours
    property var row: ({})
    property var ui: null
    property var controller: null

    property string hovered: ""

    width: parent ? parent.width : 400

    // The presets, in order; their colours come from `archelon-theme list` when it has run.
    readonly property var presets: [["crimson", "Crimson", "#e11d48"], ["ember", "Ember", "#f97316"], ["amber", "Amber", "#f59e0b"],
                                    ["forest", "Forest", "#22c55e"], ["ocean", "Ocean", "#0ea5e9"], ["indigo", "Indigo", "#6366f1"],
                                    ["violet", "Violet", "#a855f7"], ["rose", "Rose", "#ec4899"], ["mono", "Mono", "#94a3b8"],
                                    ["grey", "Grey", "#a3a3a3"], ["white", "White", "#f5f5f5"]]
    readonly property var hexes: controller ? (controller.themeHex || {}) : ({})
    readonly property string current: controller ? String(controller.get("cmd:theme") || "") : ""
    readonly property bool custom: current.startsWith("#")

    function hexOf(p) { return hexes[p[0]] || p[2]; }
    function nameOf(v) {
        if (v === "wallpaper")
            return "From the wallpaper";
        if (String(v).startsWith("#"))
            return "Your colour " + v;
        const p = presets.find(x => x[0] === v);
        return p ? p[1] : String(v);
    }
    function apply(v) { if (controller) controller.set("cmd:theme", v, -1); }

    // The swatches.
    Item {
        width: colours.width
        height: swatches.height + 48
        Flow {
            id: swatches
            x: 18
            y: 16
            width: parent.width - 36
            spacing: 10
            Repeater {
                model: colours.presets
                Rectangle {
                    id: sw
                    required property var modelData
                    readonly property bool on: colours.current === modelData[0]
                    width: 36
                    height: 36
                    radius: 18
                    color: "transparent"
                    border.width: 2
                    border.color: on ? colours.ui.text : swMouse.containsMouse ? Qt.rgba(colours.ui.text.r, colours.ui.text.g, colours.ui.text.b, 0.3) : "transparent"
                    Rectangle {
                        anchors.centerIn: parent
                        width: 28
                        height: 28
                        radius: 14
                        color: colours.hexOf(sw.modelData)
                        // Pale swatches (white) get an outline and a dark tick so they still show.
                        readonly property bool pale: Qt.color(color).hslLightness > 0.85
                        border.width: pale ? 1 : 0
                        border.color: Qt.rgba(0, 0, 0, 0.25)
                        Text {
                            anchors.centerIn: parent
                            visible: sw.on
                            text: "check"
                            font.family: colours.ui.iconFont
                            font.pixelSize: 18
                            color: parent.pale ? "#262626" : "white"
                        }
                    }
                    MouseArea {
                        id: swMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: colours.hovered = containsMouse ? sw.modelData[0] : (colours.hovered === sw.modelData[0] ? "" : colours.hovered)
                        onClicked: colours.apply(sw.modelData[0])
                    }
                }
            }
            // From the wallpaper.
            Rectangle {
                id: wall
                readonly property bool on: colours.current === "wallpaper"
                width: 36
                height: 36
                radius: 18
                color: "transparent"
                border.width: 2
                border.color: on ? colours.ui.text : wallMouse.containsMouse ? Qt.rgba(colours.ui.text.r, colours.ui.text.g, colours.ui.text.b, 0.3) : "transparent"
                Rectangle {
                    anchors.centerIn: parent
                    width: 28
                    height: 28
                    radius: 14
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#e11d48" }
                        GradientStop { position: 0.5; color: "#22c55e" }
                        GradientStop { position: 1.0; color: "#6366f1" }
                    }
                    Text {
                        anchors.centerIn: parent
                        text: wall.on ? "check" : "wallpaper"
                        font.family: colours.ui.iconFont
                        font.pixelSize: 16
                        color: "white"
                    }
                }
                MouseArea {
                    id: wallMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onContainsMouseChanged: colours.hovered = containsMouse ? "wallpaper" : (colours.hovered === "wallpaper" ? "" : colours.hovered)
                    onClicked: colours.apply("wallpaper")
                }
            }
            // Your own (shown when it's in use).
            Rectangle {
                visible: colours.custom
                width: 36
                height: 36
                radius: 18
                color: "transparent"
                border.width: 2
                border.color: colours.ui.text
                Rectangle {
                    anchors.centerIn: parent
                    width: 28
                    height: 28
                    radius: 14
                    color: colours.custom ? colours.current : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "check"
                        font.family: colours.ui.iconFont
                        font.pixelSize: 18
                        color: "white"
                    }
                }
            }
        }
        Text {
            x: 18
            anchors.top: swatches.bottom
            anchors.topMargin: 6
            text: colours.nameOf(colours.hovered || colours.current)
            font.family: colours.ui.font
            font.pixelSize: 12
            color: colours.ui.muted
        }
    }

    SetField {
        ui: colours.ui
        label: "Your own colour"
        hint: "Any colour as #rrggbb"
        mono: true
        fieldWidth: 130
        placeholder: "#e11d48"
        text: colours.custom ? colours.current : ""
        onCommitted: t => {
            const m = /^#?([0-9a-fA-F]{6})$/.exec(t.trim());
            if (m)
                colours.apply("#" + m[1].toLowerCase());
        }
    }
}
