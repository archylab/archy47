// A short list to pick from (sessions, power modes): one line each, click to pick.
//   rows: [{ key, icon, title, detail?, active? }] -> picked(key); `empty` when there are none.
import QtQuick
import "../../ArchelonSettings/Custom"

Sheet {
    id: view
    property var rows: []
    property string empty: ""
    signal picked(string key)
    bodySpacing: 0

    Repeater {
        model: view.rows
        Line {
            required property var modelData
            required property int index
            ui: view.ui
            width: parent.width
            first: index === 0
            icon: modelData.icon || ""
            title: modelData.title || ""
            detail: modelData.detail || ""
            active: !!modelData.active
            onClicked: view.picked(modelData.key)
        }
    }
    Label {
        visible: view.rows.length === 0 && view.empty !== ""
        ui: view.ui
        text: view.empty
        muted: true
    }
}
