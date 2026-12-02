// Clipboard history: what you copied, newest first, text and pictures; pinned ones stay.
// Type to search; ↑ ↓ to pick, Enter pastes it, Ctrl+P pins, Delete removes, Tab
// switches between Recent and Pinned.
//   rows: [{ id, text, isImage, image: "data:…" or "", pinned, detail }]
import QtQuick
import "../../ArchelonSettings/Custom/parts"

Sheet {
    id: view
    property var rows: []
    property int selected: 0
    property string tab: "recents"      // or "saved"
    property int pinnedCount: 0
    property bool clearArmed: false
    property bool available: true
    property int listHeight: 420
    property alias query: search.text
    signal searched(string text)
    signal tabChosen(string tab)
    signal paste(int index)
    signal pin(int index)
    signal remove(int index)
    signal needImage(int index)        // a picture row came into view

    function focusInput() { search.takeFocus(); }
    function move(d) {
        if (rows.length)
            selected = Math.max(0, Math.min(rows.length - 1, selected + d));
    }

    buttons: [{ label: view.clearArmed ? "Clear: sure?" : "Clear history", key: "clear", danger: view.clearArmed, enabled: view.tab === "recents" && view.rows.length > 0 },
              { label: "Close", key: "close" }]

    Item {
        width: parent.width
        height: 36
        Field {
            id: search
            ui: view.ui
            width: parent.width - tabs.width - 12
            height: 36
            placeholder: "Search the clipboard"
            onEdited: t => { view.selected = 0; view.searched(t); }
            onAccepted: if (view.rows.length) view.paste(view.selected)
            Keys.onPressed: event => {
                const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_N)) { view.move(1); event.accepted = true; }
                else if (event.key === Qt.Key_Up) { view.move(-1); event.accepted = true; }
                else if (event.key === Qt.Key_PageDown) { view.move(6); event.accepted = true; }
                else if (event.key === Qt.Key_PageUp) { view.move(-6); event.accepted = true; }
                else if (ctrl && event.key === Qt.Key_P) { if (view.rows.length) view.pin(view.selected); event.accepted = true; }
                else if (event.key === Qt.Key_Delete) { if (view.rows.length) view.remove(view.selected); event.accepted = true; }
                else if (event.key === Qt.Key_Tab) { view.tabChosen(view.tab === "recents" ? "saved" : "recents"); event.accepted = true; }
                else if (event.key === Qt.Key_Escape) { view.pressed("close"); event.accepted = true; }
            }
        }
        Segments {
            id: tabs
            ui: view.ui
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            options: [["recents", "Recent"], ["saved", "Pinned" + (view.pinnedCount ? " · " + view.pinnedCount : "")]]
            value: view.tab
            onChosen: v => view.tabChosen(v)
        }
    }

    ListView {
        id: list
        width: parent.width
        height: view.rows.length ? view.listHeight : 0
        visible: view.rows.length > 0
        clip: true
        spacing: 2
        model: view.rows
        currentIndex: view.selected
        boundsBehavior: Flickable.StopAtBounds
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool on: index === view.selected
            readonly property bool picture: !!modelData.isImage
            width: list.width
            height: picture ? 76 : 48
            radius: view.ui.radius
            color: on ? Qt.rgba(view.ui.accent.r, view.ui.accent.g, view.ui.accent.b, 0.14)
                 : mouse.containsMouse ? Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.05) : "transparent"
            Component.onCompleted: if (picture && !modelData.image) view.needImage(index)
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: view.paste(row.index)
            }
            Rectangle {
                id: thumb
                x: 8
                width: row.picture ? 96 : 0
                height: row.height - 12
                anchors.verticalCenter: parent.verticalCenter
                visible: row.picture
                radius: view.ui.radius
                color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.06)
                Image {
                    anchors.fill: parent
                    anchors.margins: 2
                    source: row.modelData.image || ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    sourceSize: Qt.size(192, 128)
                }
            }
            Text {
                id: kindIcon
                x: 12
                visible: !row.picture
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.pinned ? "push_pin" : "notes"
                font.family: view.ui.iconFont
                font.pixelSize: 18
                color: row.modelData.pinned ? view.ui.accent : view.ui.muted
            }
            Column {
                anchors.left: row.picture ? thumb.right : kindIcon.right
                anchors.leftMargin: 12
                anchors.right: actions.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Label { ui: view.ui; text: row.modelData.text; size: 13; elide: Text.ElideRight; wrapMode: Text.NoWrap; maximumLineCount: 1 }
                Label { ui: view.ui; visible: !!row.modelData.detail; text: row.modelData.detail || ""; size: 11; muted: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
            }
            Row {
                id: actions
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                opacity: row.on || mouse.containsMouse ? 1 : 0.35
                Pill {
                    ui: view.ui
                    icon: "push_pin"
                    primary: !!row.modelData.pinned
                    onClicked: view.pin(row.index)
                }
                Pill {
                    ui: view.ui
                    icon: "delete"
                    onClicked: view.remove(row.index)
                }
            }
        }
    }
    Label {
        visible: view.rows.length === 0
        ui: view.ui
        text: !view.available ? "The clipboard history needs cliphist and wl-clipboard, which aren't installed."
            : view.query ? "Nothing matches"
            : view.tab === "saved" ? "Nothing pinned. Pin what you paste often (Ctrl + P) and it stays."
            : "Nothing copied yet"
        muted: true
        topPadding: 20
        bottomPadding: 20
        horizontalAlignment: Text.AlignHCenter
    }
}
