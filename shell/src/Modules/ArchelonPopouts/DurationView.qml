// For how long: Do not disturb or Keep awake, from the bar's right click. Plain QtQuick
// (ArchelonDuration.qml fills it).
import QtQuick

FocusScope {
    id: view

    property var ui: ({})
    property string title: ""
    property string icon: ""
    property bool active: false
    property string status: ""      // "On until 18:30" while on
    property var options: []        // [{ label, minutes }]
    property int current: -1        // keyboard selection
    readonly property int pad: 10

    signal picked(int index)
    signal turnOff()
    signal closeRequested()

    width: 280
    implicitHeight: col.implicitHeight + pad * 2 + 2
    focus: true

    readonly property int count: options.length + (active ? 1 : 0)
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape)
            view.closeRequested();
        else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab)
            view.current = (view.current + 1) % view.count;
        else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab)
            view.current = (view.current - 1 + view.count) % view.count;
        else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && view.current >= 0)
            view.current < view.options.length ? view.picked(view.current) : view.turnOff();
        else
            return;
        event.accepted = true;
    }

    Panel { ui: view.ui }

    Column {
        id: col
        x: view.pad
        y: view.pad
        width: view.width - view.pad * 2
        spacing: 2

        Header {
            x: 6
            width: parent.width - 12
            height: 40
            ui: view.ui
            icon: view.icon
            title: view.title
            note: view.active ? view.status : "Off"
        }
        Item { width: 1; height: 4 }
        Repeater {
            model: view.options
            MenuRow {
                required property var modelData
                required property int index
                ui: view.ui
                text: modelData.label
                selected: view.current === index
                onClicked: view.picked(index)
            }
        }
        Rectangle {
            visible: view.active
            width: parent.width
            height: 1
            color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.08)
        }
        MenuRow {
            visible: view.active
            ui: view.ui
            icon: "close"
            text: "Turn off now"
            danger: true
            selected: view.current === view.options.length
            onClicked: view.turnOff()
        }
    }
}
