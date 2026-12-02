// A long list to pick one name from (fonts, icon themes, cursors), with a search box.
// items: ["Name", ...] or [[value, "Label"], ...]; `current`: the chosen value;
// `showInFont`: draw each name in its own font (for fonts). `picked(value)`.
import QtQuick

Column {
    id: pick

    property var ui: null
    property var items: []
    property var current
    property bool showInFont: false
    property string placeholder: "Search"
    property int rows: 7

    signal picked(var value)

    readonly property var entries: items.map(i => Array.isArray(i) ? i : [i, i])
    readonly property var shown: {
        const q = search.text.trim().toLowerCase();
        return q ? entries.filter(e => String(e[1]).toLowerCase().includes(q)) : entries;
    }

    width: parent ? parent.width : 400
    topPadding: 4
    bottomPadding: 12
    spacing: 6

    Component.onCompleted: Qt.callLater(() => list.positionViewAtIndex(Math.max(0, pick.shown.findIndex(e => String(e[0]) === String(pick.current))), ListView.Center))

    Rectangle {
        x: 18
        width: pick.width - 36
        height: 32
        radius: pick.ui.radius
        color: Qt.rgba(pick.ui.text.r, pick.ui.text.g, pick.ui.text.b, 0.07)
        border.color: search.activeFocus ? pick.ui.accent : "transparent"
        Text {
            id: glass
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            text: "search"
            font.family: pick.ui.iconFont
            font.pixelSize: 18
            color: pick.ui.muted
        }
        TextInput {
            id: search
            anchors.left: glass.right
            anchors.leftMargin: 8
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            font.family: pick.ui.font
            font.pixelSize: 13
            color: pick.ui.text
            clip: true
            selectByMouse: true
            Keys.onReturnPressed: if (pick.shown.length) pick.picked(pick.shown[0][0])
            Text {
                visible: !search.text
                anchors.verticalCenter: parent.verticalCenter
                text: pick.placeholder
                font: search.font
                color: pick.ui.muted
            }
        }
    }

    ListView {
        id: list
        x: 18
        width: pick.width - 36
        height: Math.min(contentHeight, 34 * pick.rows)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: pick.shown
        delegate: Rectangle {
            id: item
            required property var modelData
            readonly property bool on: String(modelData[0]) === String(pick.current)
            width: ListView.view.width
            height: 34
            radius: pick.ui.radius
            color: on ? Qt.rgba(pick.ui.accent.r, pick.ui.accent.g, pick.ui.accent.b, 0.16)
                 : itemMouse.containsMouse ? Qt.rgba(pick.ui.text.r, pick.ui.text.g, pick.ui.text.b, 0.06) : "transparent"
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.right: tick.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: item.modelData[1]
                font.family: pick.showInFont && item.modelData[0] ? item.modelData[0] : pick.ui.font
                font.pixelSize: 14
                color: item.on ? pick.ui.accent : pick.ui.text
                elide: Text.ElideRight
            }
            Text {
                id: tick
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: item.on ? "check" : ""
                font.family: pick.ui.iconFont
                font.pixelSize: 18
                color: pick.ui.accent
            }
            MouseArea {
                id: itemMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: pick.picked(item.modelData[0])
            }
        }
    }
    Text {
        x: 18
        visible: pick.shown.length === 0
        text: "Nothing matches"
        font.family: pick.ui.font
        font.pixelSize: 13
        color: pick.ui.muted
    }
}
