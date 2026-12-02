// The process monitor: how busy the computer is, then its processes with their CPU and
// memory, sortable and searchable. Select one (click, ↑ ↓) and End it (Delete); a
// second press on a process that won't go forces it.
//   rows: [{ pid, name, detail, cpu: "12.3 %", mem: "340 MB", hot: bool }]
import QtQuick
import "../../ArchelonSettings/Custom/parts"

Sheet {
    id: view
    property var rows: []
    property string sort: "cpu"
    property int selectedPid: -1
    property int armedPid: -1          // asked to end once: the next press forces it
    property var stats: []             // [{ label, value, fraction }]
    property int listHeight: 420
    property alias query: search.text
    signal searched(string text)
    signal sorted(string key)
    signal selectPid(int pid)
    signal endPid(int pid)

    function focusInput() { search.takeFocus(); }
    function index() { return rows.findIndex(r => r.pid === selectedPid); }
    function move(d) {
        if (!rows.length)
            return;
        const i = index();
        view.selectPid(rows[Math.max(0, Math.min(rows.length - 1, (i < 0 ? (d > 0 ? -1 : 0) : i) + d))].pid);
    }

    Row {
        width: parent.width
        spacing: 10
        Repeater {
            model: view.stats
            Column {
                id: stat
                required property var modelData
                width: (view.width - view.pad * 2 - 10 * (view.stats.length - 1)) / Math.max(1, view.stats.length)
                spacing: 5
                Item {
                    width: parent.width
                    height: 16
                    Label { ui: view.ui; text: stat.modelData.label; muted: true; size: 12; width: implicitWidth; wrapMode: Text.NoWrap }
                    Label { ui: view.ui; text: stat.modelData.value; size: 12; anchors.right: parent.right; width: implicitWidth; wrapMode: Text.NoWrap }
                }
                Rectangle {
                    width: parent.width
                    height: 4
                    radius: 1
                    color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.1)
                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(1, stat.modelData.fraction || 0))
                        height: parent.height
                        radius: 1
                        color: view.ui.accent
                    }
                }
            }
        }
    }

    Item {
        width: parent.width
        height: 36
        Field {
            id: search
            ui: view.ui
            width: parent.width - sortRow.width - 12
            height: 36
            placeholder: "Search processes"
            onEdited: t => view.searched(t)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Down) { view.move(1); event.accepted = true; }
                else if (event.key === Qt.Key_Up) { view.move(-1); event.accepted = true; }
                else if (event.key === Qt.Key_PageDown) { view.move(10); event.accepted = true; }
                else if (event.key === Qt.Key_PageUp) { view.move(-10); event.accepted = true; }
                else if (event.key === Qt.Key_Delete && view.selectedPid > 0) { view.endPid(view.selectedPid); event.accepted = true; }
                else if (event.key === Qt.Key_Escape) { view.pressed("close"); event.accepted = true; }
            }
        }
        Segments {
            id: sortRow
            ui: view.ui
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            options: [["cpu", "CPU"], ["memory", "Memory"], ["name", "Name"]]
            value: view.sort
            onChosen: v => view.sorted(v)
        }
    }

    ListView {
        id: list
        width: parent.width
        height: view.listHeight
        clip: true
        model: view.rows
        boundsBehavior: Flickable.StopAtBounds
        currentIndex: view.index()
        onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool on: modelData.pid === view.selectedPid
            width: list.width
            height: 40
            radius: view.ui.radius
            color: on ? Qt.rgba(view.ui.accent.r, view.ui.accent.g, view.ui.accent.b, 0.14)
                 : mouse.containsMouse ? Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.05) : "transparent"
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: view.selectPid(row.modelData.pid)
            }
            Column {
                x: 10
                width: parent.width - numbers.width - 110
                anchors.verticalCenter: parent.verticalCenter
                Label { ui: view.ui; text: row.modelData.name; size: 13; elide: Text.ElideRight; wrapMode: Text.NoWrap }
                Label { ui: view.ui; text: row.modelData.detail; size: 11; muted: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
            }
            Row {
                id: numbers
                anchors.right: parent.right
                anchors.rightMargin: 96
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0
                Text {
                    width: 70
                    horizontalAlignment: Text.AlignRight
                    text: row.modelData.cpu
                    font.family: view.ui.mono
                    font.pixelSize: 12
                    color: row.modelData.hot ? view.ui.accent : view.ui.text
                    font.weight: view.sort === "cpu" ? Font.DemiBold : Font.Normal
                }
                Text {
                    width: 84
                    horizontalAlignment: Text.AlignRight
                    text: row.modelData.mem
                    font.family: view.ui.mono
                    font.pixelSize: 12
                    color: view.ui.text
                    font.weight: view.sort === "memory" ? Font.DemiBold : Font.Normal
                }
            }
            Pill {
                id: endButton
                ui: view.ui
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                label: view.armedPid === row.modelData.pid ? "Force quit" : "End"
                danger: view.armedPid === row.modelData.pid
                visible: row.on
                onClicked: view.endPid(row.modelData.pid)
            }
        }
    }
}
