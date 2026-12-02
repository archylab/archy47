// The shortcut cheat sheet: what each shortcut does, its keys on the right, searchable.
//   rows: [{ keys: "Super + Space", title: "Beacon" }]
import QtQuick
import "../../ArchelonSettings/Custom/parts"

Sheet {
    id: view
    property var rows: []
    property bool all: false
    property int listHeight: 460
    property alias query: search.text
    signal searched(string text)
    signal allToggled(bool on)

    function focusInput() { search.takeFocus(); }

    buttons: [{ label: "Change shortcuts", key: "settings" }, { label: "Close", key: "close", primary: true }]

    Field {
        id: search
        ui: view.ui
        width: parent.width
        height: 36
        placeholder: "Search shortcuts or keys"
        onEdited: t => view.searched(t)
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) { view.pressed("close"); event.accepted = true; }
            else if (event.key === Qt.Key_Down) { list.flick(0, -800); event.accepted = true; }
            else if (event.key === Qt.Key_Up) { list.flick(0, 800); event.accepted = true; }
        }
    }
    ListView {
        id: list
        width: parent.width
        height: Math.min(view.listHeight, Math.max(40, contentHeight))
        clip: true
        model: view.rows
        boundsBehavior: Flickable.StopAtBounds
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            width: list.width
            height: 36
            Rectangle {
                visible: row.index > 0
                width: parent.width
                height: 1
                color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.06)
            }
            Label {
                x: 4
                width: parent.width - keyChip.width - 20
                anchors.verticalCenter: parent.verticalCenter
                ui: view.ui
                text: row.modelData.title
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
                muted: !row.modelData.described
            }
            Rectangle {
                id: keyChip
                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                width: keyText.implicitWidth + 16
                height: 24
                radius: view.ui.radius
                color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.07)
                border.width: 1
                border.color: Qt.rgba(view.ui.accent.r, view.ui.accent.g, view.ui.accent.b, 0.35)
                Text {
                    id: keyText
                    anchors.centerIn: parent
                    text: row.modelData.keys
                    font.family: view.ui.mono
                    font.pixelSize: 12
                    color: view.ui.text
                }
            }
        }
    }
    Label {
        visible: view.rows.length === 0
        ui: view.ui
        text: view.query ? "No shortcut matches" : "Reading Hyprland's shortcuts…"
        muted: true
    }
    Item {
        width: parent.width
        height: 26
        Label { ui: view.ui; text: "Also show shortcuts without a description"; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 50; size: 12; muted: true }
        Toggle {
            ui: view.ui
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: view.all
            onToggled: on => view.allToggled(on)
        }
    }
}
