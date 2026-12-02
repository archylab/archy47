// One row of a settings card: its label and hint on the left, its control on the right.
// `item` is a row from S.cards(); `ui` is ArchelonSettingsView (colours, signals, focus).
import QtQuick
import "settings.js" as S

Item {
    id: row

    property var item: ({})
    property var ui: null
    property bool first: false

    readonly property var r: item.row || ({})
    // Read live (not from `item`), so a change redraws this row without rebuilding the page.
    readonly property var value: ui && item.key ? ui.valueOf(item.key) : undefined
    readonly property string kind: item.kind || ""
    readonly property bool focused: ui && ui.focusedRow && ui.focusedRow.index === item.index
    readonly property bool menuOpen: ui && ui.openMenu === item.index
    readonly property bool armed: ui && ui.armed === item.index
    readonly property bool tall: !!(r.hint) || armed

    Component.onCompleted: if (ui) ui.rowItems[item.index] = row
    Component.onDestruction: if (ui && ui.rowItems[item.index] === row) delete ui.rowItems[item.index]

    height: kind === "custom" ? Math.max(56, custom.height) : kind === "info" ? info.implicitHeight + 24
          : (tall ? 62 : 52) + (menuOpen ? menu.height + 8 : 0)

    // The line between rows, and the keyboard's place.
    Rectangle {
        visible: !row.first
        x: 16
        width: parent.width - 32
        height: 1
        color: Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.07)
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: 3
        radius: ui.radius
        visible: row.focused || rowMouse.containsMouse
        color: row.focused ? Qt.rgba(ui.accent.r, ui.accent.g, ui.accent.b, 0.10) : Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.03)
        border.color: row.focused ? Qt.rgba(ui.accent.r, ui.accent.g, ui.accent.b, 0.5) : "transparent"
    }

    // A whole-row click: switches flip, pages open, buttons run.
    MouseArea {
        id: rowMouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: row.kind !== "info" && row.kind !== "custom"
        cursorShape: row.kind === "toggle" || row.kind === "page" || row.kind === "action" ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            for (let i = 0; i < ui.targets.length; i++)
                if (ui.targets[i].index === row.item.index)
                    ui.focusIndex = i;
            if (row.kind === "toggle" || row.kind === "page" || row.kind === "action"
                    || (row.kind === "choice" && (row.r.options || []).length > 4))
                ui.activateRow(row.item);
            ui.focusInput();
        }
    }

    // ---- label ---------------------------------------------------------------------
    Item {
        id: labelBox
        visible: row.kind !== "custom" && row.kind !== "info"
        x: 18
        y: 0
        width: Math.max(80, row.width - 36 - control.width - 16)
        height: row.tall ? 62 : 52
        Text {
            id: leadIcon
            visible: !!row.r.icon
            anchors.verticalCenter: parent.verticalCenter
            text: row.r.icon || ""
            font.family: ui.iconFont
            font.pixelSize: 20
            color: row.kind === "action" ? ui.accent : ui.muted
        }
        Column {
            anchors.left: leadIcon.visible ? leadIcon.right : parent.left
            anchors.leftMargin: leadIcon.visible ? 12 : 0
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Text {
                width: parent.width
                text: row.kind === "action" ? row.r.action : (row.r.label || "")
                font.family: ui.font
                font.pixelSize: 14
                color: row.kind === "action" && row.r.confirm ? (row.armed ? ui.accent : ui.text) : ui.text
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                visible: !!row.r.hint || row.armed
                text: row.armed ? "Press again to " + (row.r.action || "").toLowerCase() : (row.r.hint || "")
                font.family: ui.font
                font.pixelSize: 12
                color: row.armed ? ui.accent : ui.muted
                elide: Text.ElideRight
            }
        }
    }

    // ---- control -------------------------------------------------------------------
    Item {
        id: control
        anchors.right: parent.right
        anchors.rightMargin: 18
        y: ((row.tall ? 62 : 52) - height) / 2
        visible: row.kind !== "custom" && row.kind !== "info"
        width: row.kind === "toggle" ? 44
             : row.kind === "slider" ? (row.r.offValue !== undefined ? 308 : 260)
             : row.kind === "choice" ? (segmented.visible ? segmented.width : menuButton.width)
             : row.kind === "text" ? 240
             : row.kind === "color" ? 140
             : row.kind === "page" ? 24
             : row.kind === "action" ? (row.r.icon ? 24 : 0)
             : 0
        height: 30

        // Switch.
        Rectangle {
            visible: row.kind === "toggle"
            width: 44; height: 24
            anchors.verticalCenter: parent.verticalCenter
            radius: 12
            color: row.value ? ui.accent : Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.16)
            Behavior on color { ColorAnimation { duration: 120 } }
            Rectangle {
                width: 18; height: 18; radius: 9
                y: 3
                x: row.value ? 23 : 3
                color: row.value ? "white" : Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.75)
                Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            }
        }

        // Slider (with a switch beside it when it can be "automatic": offValue).
        Item {
            id: slider
            visible: row.kind === "slider"
            anchors.fill: parent
            readonly property bool canOff: row.r.offValue !== undefined
            readonly property bool off: S.sliderOff(row.r, row.value)
            readonly property real t: S.sliderT(row.r, row.value)
            Rectangle {
                id: offSwitch
                visible: slider.canOff
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 36; height: 20; radius: 10
                color: !slider.off ? ui.accent : Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.16)
                Rectangle {
                    width: 14; height: 14; radius: 7; y: 3
                    x: !slider.off ? 19 : 3
                    color: !slider.off ? "white" : Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.75)
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ui.setValue(row.item.key, slider.off ? S.sliderOnValue(row.r) : row.r.offValue, row.item.index)
                }
            }
            Text {
                id: valueText
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 64
                horizontalAlignment: Text.AlignRight
                text: S.formatValue(row.r, row.value)
                font.family: ui.mono
                font.pixelSize: 12
                color: ui.muted
            }
            Item {
                id: track
                anchors.left: slider.canOff ? offSwitch.right : parent.left
                anchors.leftMargin: slider.canOff ? 12 : 0
                anchors.right: valueText.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                height: 20
                opacity: slider.off ? 0.35 : 1
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width; height: 4; radius: 2
                    color: Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.14)
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * slider.t; height: 4; radius: 2
                    color: ui.accent
                }
                Rectangle {
                    width: 16; height: 16; radius: 8
                    anchors.verticalCenter: parent.verticalCenter
                    x: (parent.width - width) * slider.t
                    color: ui.accent
                    border.color: ui.surface
                    border.width: 2
                }
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    cursorShape: Qt.PointingHandCursor
                    function setAt(mx) { ui.setValue(row.item.key, S.sliderValue(row.r, (mx - 6) / track.width), row.item.index); }
                    onPressed: mouse => setAt(mouse.x)
                    onPositionChanged: mouse => { if (pressed) setAt(mouse.x); }
                }
            }
        }

        // Choice: a segmented control for a few, a menu for more.
        Row {
            id: segmented
            visible: row.kind === "choice" && (row.r.options || []).length <= 4
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Repeater {
                model: segmented.visible ? row.r.options : []
                Rectangle {
                    id: seg
                    required property var modelData
                    readonly property bool on: String(modelData[0]) === String(row.value)
                    height: 30
                    width: segText.implicitWidth + 24
                    radius: ui.radius
                    color: on ? ui.accent : Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.07)
                    Text {
                        id: segText
                        anchors.centerIn: parent
                        text: seg.modelData[1]
                        font.family: ui.font
                        font.pixelSize: 12
                        font.weight: seg.on ? Font.DemiBold : Font.Normal
                        color: seg.on ? "white" : ui.text
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { ui.setValue(row.item.key, seg.modelData[0], row.item.index); ui.focusInput(); }
                    }
                }
            }
        }
        Rectangle {
            id: menuButton
            visible: row.kind === "choice" && !segmented.visible
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: 30
            width: Math.min(240, menuLabel.implicitWidth + 44)
            radius: ui.radius
            color: Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.07)
            border.color: row.menuOpen ? Qt.rgba(ui.accent.r, ui.accent.g, ui.accent.b, 0.6) : "transparent"
            Text {
                id: menuLabel
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.right: chevron.left
                anchors.verticalCenter: parent.verticalCenter
                text: S.choiceLabel(row.r, row.value)
                font.family: ui.font
                font.pixelSize: 13
                color: ui.text
                elide: Text.ElideRight
            }
            Text {
                id: chevron
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: row.menuOpen ? "expand_less" : "expand_more"
                font.family: ui.iconFont
                font.pixelSize: 18
                color: ui.muted
            }
        }

        // Text and colour fields.
        Rectangle {
            visible: row.kind === "text" || row.kind === "color"
            anchors.fill: parent
            radius: ui.radius
            color: Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.07)
            border.color: field.activeFocus ? ui.accent : "transparent"
            Rectangle {
                id: swatch
                visible: row.kind === "color"
                x: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 20; height: 20; radius: 5
                color: row.kind === "color" ? (row.value || "transparent") : "transparent"
                border.color: Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.25)
            }
            TextInput {
                id: field
                anchors.left: swatch.visible ? swatch.right : parent.left
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: row.value === undefined || row.value === null ? "" : String(row.value)
                font.family: row.kind === "color" ? ui.mono : ui.font
                font.pixelSize: 13
                color: ui.text
                clip: true
                selectByMouse: true
                function commit() {
                    if (text !== String(row.value === undefined ? "" : row.value))
                        ui.setValue(row.item.key, text, row.item.index);
                    ui.focusInput();
                }
                onEditingFinished: commit()
                Keys.onEscapePressed: { text = String(row.value || ""); ui.focusInput(); }
                Text {
                    visible: !field.text && !!row.r.placeholder
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.r.placeholder || ""
                    font: field.font
                    color: ui.muted
                }
            }
            Connections {
                target: ui
                function onEditRequested(index) {
                    if (index === row.item.index) {
                        field.forceActiveFocus();
                        field.selectAll();
                    }
                }
            }
        }

        // Page: a chevron. Action: its icon is on the left, nothing here unless it opens.
        Text {
            visible: row.kind === "page"
            anchors.centerIn: parent
            text: "chevron_right"
            font.family: ui.iconFont
            font.pixelSize: 22
            color: ui.muted
        }
    }

    // The open menu, under the row.
    Column {
        id: menu
        visible: row.menuOpen
        x: row.width - width - 18
        y: (row.tall ? 62 : 52) - 4
        width: 260
        Repeater {
            model: row.menuOpen ? row.r.options : []
            Rectangle {
                id: opt
                required property var modelData
                readonly property bool on: String(modelData[0]) === String(row.value)
                width: menu.width
                height: 32
                radius: ui.radius
                color: on ? Qt.rgba(ui.accent.r, ui.accent.g, ui.accent.b, 0.18)
                     : optMouse.containsMouse ? Qt.rgba(ui.text.r, ui.text.g, ui.text.b, 0.06) : "transparent"
                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: opt.modelData[1]
                    font.family: ui.font
                    font.pixelSize: 13
                    color: opt.on ? ui.accent : ui.text
                }
                Text {
                    visible: opt.on
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: "check"
                    font.family: ui.iconFont
                    font.pixelSize: 18
                    color: ui.accent
                }
                MouseArea {
                    id: optMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: { ui.setValue(row.item.key, opt.modelData[0], row.item.index); ui.openMenu = -1; ui.focusInput(); }
                }
            }
        }
    }

    // ---- information, and custom components ------------------------------------------
    Text {
        id: info
        visible: row.kind === "info"
        x: 18
        y: 12
        width: row.width - 36
        text: row.r.info || ""
        wrapMode: Text.WordWrap
        font.family: ui.font
        font.pixelSize: 13
        color: ui.muted
    }
    // Custom components get their row, the view and the controller as they're made, so
    // their bindings never see them missing.
    Loader {
        id: custom
        width: row.width
        Component.onCompleted: if (row.kind === "custom")
            setSource("Custom/" + row.r.custom + ".qml", { row: row.r, ui: row.ui, controller: row.ui.controller })
    }
    Item {
        visible: row.kind === "custom" && custom.status === Loader.Error
        width: row.width
        height: 56
        Text {
            anchors.centerIn: parent
            text: (row.r.custom || "") + " (coming)"
            font.family: ui.mono
            font.pixelSize: 12
            color: ui.muted
        }
    }
}
