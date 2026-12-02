// A searchable list to pick one from: apps (open with…), shortcuts, clipboard entries
// use their own; this one is the plain one: an icon or picture, a name, a detail.
//   rows: [{ title, detail?, icon?, iconSource? }]; Enter or a click -> picked(index).
// `target` shows what's being opened (a file or link); `remember` adds a switch.
import QtQuick
import "../../ArchelonSettings/Custom/parts"

Sheet {
    id: view
    property var rows: []
    property int selected: 0
    property string target: ""
    property string placeholder: "Search"
    property bool rememberable: false
    property bool remember: false
    property string rememberLabel: "Always use this app for these"
    property int listHeight: 320
    property alias query: search.text
    signal searched(string text)
    signal picked(int index)
    signal rememberToggled(bool on)

    function focusInput() { search.takeFocus(); }
    function move(d) {
        if (rows.length)
            selected = Math.max(0, Math.min(rows.length - 1, selected + d));
    }

    Label {
        visible: view.target !== ""
        ui: view.ui
        text: view.target
        mono: true
        muted: true
        size: 12
        elide: Text.ElideMiddle
        wrapMode: Text.NoWrap
    }
    Field {
        id: search
        ui: view.ui
        width: parent.width
        height: 36
        placeholder: view.placeholder
        onEdited: t => { view.selected = 0; view.searched(t); }
        onAccepted: if (view.rows.length) view.picked(view.selected)
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) { view.move(1); event.accepted = true; }
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) { view.move(-1); event.accepted = true; }
            else if (event.key === Qt.Key_PageDown) { view.move(6); event.accepted = true; }
            else if (event.key === Qt.Key_PageUp) { view.move(-6); event.accepted = true; }
            else if (event.key === Qt.Key_Escape) { view.pressed("close"); event.accepted = true; }
        }
    }
    ListView {
        id: list
        width: parent.width
        height: Math.min(view.listHeight, Math.max(44, contentHeight))
        clip: true
        model: view.rows
        currentIndex: view.selected
        boundsBehavior: Flickable.StopAtBounds
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            width: list.width
            height: 44
            radius: view.ui.radius
            color: index === view.selected ? Qt.rgba(view.ui.accent.r, view.ui.accent.g, view.ui.accent.b, 0.16)
                 : mouse.containsMouse ? Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.05) : "transparent"
            Image {
                id: pic
                x: 10
                width: 26; height: 26
                anchors.verticalCenter: parent.verticalCenter
                source: row.modelData.iconSource || ""
                sourceSize: Qt.size(52, 52)
                visible: status === Image.Ready
            }
            Text {
                x: 10
                width: 26
                anchors.verticalCenter: parent.verticalCenter
                visible: !pic.visible
                horizontalAlignment: Text.AlignHCenter
                text: row.modelData.icon || "apps"
                font.family: view.ui.iconFont
                font.pixelSize: 22
                color: view.ui.muted
            }
            Column {
                x: 48
                width: parent.width - 58
                anchors.verticalCenter: parent.verticalCenter
                Label { ui: view.ui; text: row.modelData.title || ""; elide: Text.ElideRight; wrapMode: Text.NoWrap; size: 14 }
                Label { ui: view.ui; visible: !!row.modelData.detail; text: row.modelData.detail || ""; muted: true; size: 11; elide: Text.ElideRight; wrapMode: Text.NoWrap }
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: view.picked(row.index)
            }
        }
    }
    Label {
        visible: view.rows.length === 0
        ui: view.ui
        text: "Nothing found"
        muted: true
    }
    Item {
        visible: view.rememberable
        width: parent.width
        height: 26
        Label { ui: view.ui; text: view.rememberLabel; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 50; size: 12 }
        Toggle {
            ui: view.ui
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: view.remember
            onToggled: on => view.rememberToggled(on)
        }
    }
}
