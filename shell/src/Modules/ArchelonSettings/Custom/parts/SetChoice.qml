// A settings line with one of a few choices: options [[value, "Label"], ...]. Up to
// `segmentsUpTo` show side by side; more open as a list under the line (in place).
// `chosen(value)`. A value that isn't among the options shows as itself.
import QtQuick

Item {
    id: row

    property var ui: null
    property string label: ""
    property string hint: ""
    property var options: []
    property var value
    property int segmentsUpTo: 4
    property bool first: false
    property bool open: false

    signal chosen(var value)

    onOpenChanged: if (open)
        Qt.callLater(() => list.positionViewAtIndex(Math.max(0, options.findIndex(o => String(o[0]) === String(value))), ListView.Contain))

    readonly property bool segmented: options.length <= segmentsUpTo
    readonly property real lineHeight: hint ? 62 : 52
    readonly property string currentLabel: {
        for (const o of options)
            if (String(o[0]) === String(value))
                return o[1];
        return value === undefined || value === null ? "" : String(value);
    }

    width: parent ? parent.width : 400
    height: lineHeight + (open && !segmented ? menu.height + 8 : 0)
    opacity: enabled ? 1 : 0.45

    Rectangle {
        visible: !row.first
        x: 16
        width: parent.width - 32
        height: 1
        color: Qt.rgba(row.ui.text.r, row.ui.text.g, row.ui.text.b, 0.07)
    }
    Column {
        x: 18
        y: (row.lineHeight - height) / 2
        width: Math.max(80, parent.width - 36 - (row.segmented ? segs.width : button.width) - 16)
        spacing: 3
        Text {
            width: parent.width
            text: row.label
            font.family: row.ui.font
            font.pixelSize: 14
            color: row.ui.text
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            visible: !!row.hint
            text: row.hint
            font.family: row.ui.font
            font.pixelSize: 12
            color: row.ui.muted
            elide: Text.ElideRight
        }
    }

    Row {
        id: segs
        visible: row.segmented
        anchors.right: parent.right
        anchors.rightMargin: 18
        y: (row.lineHeight - 30) / 2
        spacing: 2
        Repeater {
            model: row.segmented ? row.options : []
            Rectangle {
                id: seg
                required property var modelData
                readonly property bool on: String(modelData[0]) === String(row.value)
                height: 30
                width: segText.implicitWidth + 24
                radius: row.ui.radius
                color: on ? row.ui.accent : Qt.rgba(row.ui.text.r, row.ui.text.g, row.ui.text.b, 0.07)
                Text {
                    id: segText
                    anchors.centerIn: parent
                    text: seg.modelData[1]
                    font.family: row.ui.font
                    font.pixelSize: 12
                    font.weight: seg.on ? Font.DemiBold : Font.Normal
                    color: seg.on ? "white" : row.ui.text
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: row.enabled
                    cursorShape: Qt.PointingHandCursor
                    onClicked: row.chosen(seg.modelData[0])
                }
            }
        }
    }

    Rectangle {
        id: button
        visible: !row.segmented
        anchors.right: parent.right
        anchors.rightMargin: 18
        y: (row.lineHeight - height) / 2
        height: 30
        width: Math.min(260, Math.max(90, buttonText.implicitWidth + 44))
        radius: row.ui.radius
        color: Qt.rgba(row.ui.text.r, row.ui.text.g, row.ui.text.b, 0.07)
        border.color: row.open ? Qt.rgba(row.ui.accent.r, row.ui.accent.g, row.ui.accent.b, 0.6) : "transparent"
        Text {
            id: buttonText
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: chevron.left
            anchors.verticalCenter: parent.verticalCenter
            text: row.currentLabel
            font.family: row.ui.font
            font.pixelSize: 13
            color: row.ui.text
            elide: Text.ElideRight
        }
        Text {
            id: chevron
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: row.open ? "expand_less" : "expand_more"
            font.family: row.ui.iconFont
            font.pixelSize: 18
            color: row.ui.muted
        }
        MouseArea {
            anchors.fill: parent
            enabled: row.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: row.open = !row.open
        }
    }

    // The list, under the line; long lists scroll.
    Rectangle {
        id: menu
        visible: row.open && !row.segmented
        x: Math.max(18, row.width - width - 18)
        y: row.lineHeight - 4
        width: Math.min(300, row.width - 36)
        height: Math.min(list.contentHeight, 32 * 8) + 8
        radius: row.ui.radius
        color: Qt.rgba(row.ui.text.r, row.ui.text.g, row.ui.text.b, 0.04)
        ListView {
            id: list
            anchors.fill: parent
            anchors.margins: 4
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: row.open && !row.segmented ? row.options : []
            delegate: Rectangle {
                id: opt
                required property var modelData
                readonly property bool on: String(modelData[0]) === String(row.value)
                width: ListView.view.width
                height: 32
                radius: row.ui.radius
                color: on ? Qt.rgba(row.ui.accent.r, row.ui.accent.g, row.ui.accent.b, 0.18)
                     : optMouse.containsMouse ? Qt.rgba(row.ui.text.r, row.ui.text.g, row.ui.text.b, 0.06) : "transparent"
                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.right: check.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: opt.modelData[1]
                    font.family: row.ui.font
                    font.pixelSize: 13
                    color: opt.on ? row.ui.accent : row.ui.text
                    elide: Text.ElideRight
                }
                Text {
                    id: check
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: opt.on ? "check" : ""
                    font.family: row.ui.iconFont
                    font.pixelSize: 18
                    color: row.ui.accent
                }
                MouseArea {
                    id: optMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    // Tell first, then close: closing empties the list, which destroys this
                    // very line, and nothing after that can be reached from here.
                    onClicked: {
                        const owner = row, picked = opt.modelData[0];
                        owner.chosen(picked);
                        owner.open = false;
                    }
                }
            }
        }
    }
}
