// A desktop or lock-screen widget an Archelon plugin adds ([[widget]] with where =
// "desktop" or "lock"). The widget kind is its key, "plugin:<plugin>:<widget>"; what it
// shows comes from the plugin's Lua through ArchelonPluginHost ({title, text, icon, value,
// on, urgent, tooltip, hidden, steps, rows}), drawn on an Archelon card: the title in the
// caption, then either the text big or, when it has rows and room for them, a line per
// row (a state icon, its text, a quiet detail); at the bottom its steps as a strip (a
// short card's rows become one, with their names on one line above it), or a meter for
// the level. A row's own steps are a small strip beside its detail; a mark (GitHub,
// GitLab...) goes before the title. A click runs its click
// action, a click on a row with a link opens it (not on the lock screen); a right click
// is the desktop's own menu for the widget.
import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import "../../Services/plugins.js" as P

Item {
    id: root

    property real widgetWidth: 260
    property real widgetHeight: 150
    property real defaultWidth: 260
    property real defaultHeight: 150
    property real minWidth: 160
    property real minHeight: 90
    property string instanceId: ""
    property var instanceData: null
    property bool lockScreen: false
    property string widgetKey: ""
    readonly property var cfg: instanceData?.config ?? ({})
    enabled: instanceData?.enabled ?? true

    readonly property var def: ArchelonPluginHost.widgetDef(root.widgetKey)
    readonly property var face: ArchelonPluginHost.face(root.widgetKey)
    readonly property color ink: root.face.urgent || root.face.error ? Theme.error : root.face.on ? Theme.primary : Theme.surfaceText
    readonly property bool fine: !!root.def && !root.face.error
    // Rows instead of the big text, when it has any and the card is tall enough for them.
    readonly property bool listed: root.fine && lines.shown > 0
    // The foot it asked for (steps or a level); else, with rows that aren't drawn, their states.
    readonly property bool footed: (root.fine && root.face.steps.length > 0) || root.face.value >= 0
    readonly property var strip: root.fine ? P.strip(root.face, root.listed) : []
    readonly property int rowHeight: 26
    // A short card with a foot: smaller text and a thinner foot, so both clear the caption.
    readonly property bool tight: root.height < 120 && foot.visible
    // A short card with rows: every row on one line, as a state icon and its name.
    readonly property bool chipped: root.fine && root.tight && !root.listed && root.face.rows.length > 1

    function stateColor(state) {
        return state === "bad" ? Theme.error : state === "ok" || state === "busy" ? Theme.primary : Theme.withAlpha(Theme.surfaceText, 0.45);
    }

    // Under the card, so a row with a link takes its own click. The left button only: a
    // right click on a desktop widget is the desktop's (its menu: edit, remove), so a
    // plugin's right_click is for the bar.
    MouseArea {
        anchors.fill: parent
        enabled: !root.lockScreen && !!root.def && root.def.click
        acceptedButtons: Qt.LeftButton
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: ArchelonPluginHost.click(root.widgetKey, "left")
    }

    ArchelonCard {
        title: root.face.title || "Plugin"
        mark: root.face.mark
        detail: root.def ? (root.face.error ? "Error" : root.face.tooltip) : "Plugin off"
        transparency: root.cfg.transparency ?? 0.72
        visible: !root.face.hidden

        Row {
            visible: !root.listed && !root.chipped
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: foot.visible ? foot.top : parent.bottom
            anchors.bottomMargin: foot.visible ? (root.tight ? 7 : 12) : 0
            spacing: root.tight ? 8 : 12

            DIcon {
                id: glyph
                anchors.verticalCenter: parent.verticalCenter
                name: root.face.error ? "error" : root.face.icon
                size: root.tight ? 18 : Math.min(40, Math.max(24, root.height * 0.24))
                color: root.ink
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - glyph.width - parent.spacing
                text: root.face.error || root.face.text || (root.face.value >= 0 ? Math.round(root.face.value * 100) + "%" : (root.def ? "" : "Turn its plugin on in Settings"))
                fontToken: root.face.mono ? "display" : "ui"
                font.features: { "tnum": 1 }
                font.pixelSize: root.face.error || !root.def ? Theme.fontSizeMedium : root.tight ? 16 : Math.min(40, Math.max(18, root.height * 0.22))
                font.weight: root.face.error || root.tight ? Font.Normal : Font.Light
                color: root.face.error || !root.def ? Theme.surfaceVariantText : Theme.surfaceText
                elide: Text.ElideRight
                maximumLineCount: root.tight ? 1 : 2
                wrapMode: root.tight ? Text.NoWrap : Text.Wrap
            }
        }

        Row {
            id: chips
            visible: root.chipped
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: foot.top
            anchors.bottomMargin: 8
            height: 18
            spacing: 12
            clip: true

            Repeater {
                model: root.chipped ? root.face.rows : []

                Row {
                    id: chip
                    required property var modelData
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    DIcon {
                        visible: chip.modelData.icon !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        name: chip.modelData.icon
                        size: 14
                        filled: chip.modelData.state === "bad"
                        color: root.stateColor(chip.modelData.state)
                        RotationAnimation on rotation {
                            running: chip.modelData.busy
                            loops: Animation.Infinite
                            from: 0
                            to: 360
                            duration: 1100
                        }
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: chip.modelData.text
                        font.pixelSize: Theme.fontSizeSmall + 1
                        color: chip.modelData.state === "idle" ? Theme.withAlpha(Theme.surfaceText, 0.5) : Theme.surfaceText
                        wrapMode: Text.NoWrap
                    }
                }
            }
        }

        Column {
            id: lines
            visible: root.listed
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: root.footed ? foot.top : parent.bottom
            anchors.bottomMargin: root.footed ? 10 : 0
            // Outdented, so a row's highlight reaches past its text.
            anchors.leftMargin: -8
            anchors.rightMargin: -8
            clip: true

            readonly property int shown: P.rowsShown(root.face.rows.length, height, root.rowHeight)

            Repeater {
                model: root.listed ? root.face.rows.slice(0, lines.shown) : []

                Rectangle {
                    id: line
                    required property var modelData
                    required property int index
                    readonly property bool link: modelData.open && !root.lockScreen

                    width: lines.width
                    height: root.rowHeight
                    radius: Math.min(Theme.cornerRadius, 8)
                    color: hit.containsMouse ? Theme.withAlpha(Theme.surfaceText, 0.07) : "transparent"
                    Behavior on color { ColorAnimation { duration: 120 } }

                    DIcon {
                        id: mark
                        visible: line.modelData.icon !== ""
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        name: line.modelData.icon
                        size: 16
                        filled: line.modelData.state === "bad"
                        color: root.stateColor(line.modelData.state)
                        RotationAnimation on rotation {
                            running: line.modelData.busy
                            loops: Animation.Infinite
                            from: 0
                            to: 360
                            duration: 1100
                        }
                    }
                    StyledText {
                        id: name
                        anchors.left: mark.visible ? mark.right : parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, line.width - x - 8 - (note.text ? Math.min(note.implicitWidth, line.width * 0.5) + 10 : 0)
                                        - (mini.visible ? mini.width + 10 : 0))
                        text: line.modelData.text
                        font.pixelSize: Theme.fontSizeSmall + 1
                        color: Theme.surfaceText
                        elide: Text.ElideRight
                        wrapMode: Text.NoWrap
                    }
                    StyledText {
                        id: note
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.baseline: name.baseline
                        width: Math.min(implicitWidth, line.width * 0.5)
                        horizontalAlignment: Text.AlignRight
                        text: line.modelData.detail
                        font.pixelSize: Theme.fontSizeSmall
                        font.features: { "tnum": 1 }
                        color: line.modelData.state === "bad" ? Theme.error : Theme.withAlpha(Theme.surfaceText, 0.5)
                        elide: Text.ElideRight
                        wrapMode: Text.NoWrap
                    }
                    ArchelonSteps {
                        id: mini
                        visible: line.modelData.steps.length > 0 && line.width >= 240
                        anchors.right: note.text ? note.left : parent.right
                        anchors.rightMargin: note.text ? 10 : 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(64, Math.max(28, line.modelData.steps.length * 10))
                        height: 4
                        steps: line.modelData.steps
                    }
                    MouseArea {
                        id: hit
                        anchors.fill: parent
                        enabled: line.link
                        hoverEnabled: enabled
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ArchelonPluginHost.click(root.widgetKey, "left", line.index)
                    }
                }
            }
            StyledText {
                visible: root.listed && lines.shown < root.face.rows.length
                x: 8
                height: root.rowHeight
                verticalAlignment: Text.AlignVCenter
                text: "+" + (root.face.rows.length - lines.shown) + " more"
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.withAlpha(Theme.surfaceText, 0.4)
            }
        }

        // The foot: its steps, or a meter for its level.
        Item {
            id: foot
            visible: root.footed || root.strip.length > 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root.tight ? 4 : 6

            ArchelonSteps {
                visible: root.strip.length > 0
                anchors.fill: parent
                steps: root.strip
            }
            ArchelonMeter {
                visible: root.strip.length === 0
                anchors.fill: parent
                value: Math.max(0, root.face.value)
                fillColor: root.face.urgent ? Theme.error : Theme.primary
            }
        }
    }
}
