// An app's tray menu (the StatusNotifier menu, from QsMenuOpener): its entries, ticks and
// radio marks, submenus in place with a way back, and hiding the icon behind the chevron.
// Plain QtQuick: TrayMenu.qml turns the menu into `entries`.
import QtQuick

FocusScope {
    id: view

    property var ui: ({})
    property string title: ""
    property bool nested: false     // in a submenu: a Back row
    property bool hidden: false     // the icon is behind the bar's chevron
    // [{ text, icon (a picture), enabled, separator, check (0/1/2), checked, submenu }]
    property var entries: []
    property int current: -1
    property real maxHeight: 700
    readonly property int pad: 6

    signal activated(int index)
    signal back()
    signal toggleHidden()
    signal closeRequested()

    width: Math.max(220, Math.min(360, measure.width + 90))
    implicitHeight: Math.min(maxHeight, col.implicitHeight + pad * 2 + 2)
    focus: true

    // The widest label, for the menu's width.
    TextMetrics {
        id: measure
        font.family: view.ui.font
        font.pixelSize: 13
        text: view.entries.reduce((w, e) => (e.text || "").length > w.length ? e.text : w, view.title)
    }

    function step(dir) {
        const n = view.entries.length;
        for (let i = 1; i <= n; i++) {
            const k = ((view.current < 0 && dir < 0 ? n : view.current) + dir * i + n * 2) % n;
            const e = view.entries[k];
            if (e && !e.separator && e.enabled !== false) {
                view.current = k;
                return;
            }
        }
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape)
            view.nested ? view.back() : view.closeRequested();
        else if (event.key === Qt.Key_Left && view.nested)
            view.back();
        else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab)
            view.step(1);
        else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab)
            view.step(-1);
        else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space || event.key === Qt.Key_Right) && view.current >= 0)
            view.activated(view.current);
        else
            return;
        event.accepted = true;
    }
    onEntriesChanged: current = -1

    Panel { ui: view.ui }

    Flickable {
        x: view.pad
        y: view.pad
        width: view.width - view.pad * 2
        height: view.height - view.pad * 2
        contentHeight: col.implicitHeight
        clip: true
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: col
            width: parent.width
            spacing: 0

            MenuRow {
                ui: view.ui
                visible: view.nested
                icon: "arrow_back"
                text: "Back"
                onClicked: view.back()
            }
            MenuRow {
                ui: view.ui
                visible: !view.nested
                text: view.title
                detail: view.hidden ? "Show in bar" : "Hide"
                opacity: 0.85
                onClicked: view.toggleHidden()
            }
            Rectangle {
                width: parent.width
                height: 9
                color: "transparent"
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 8
                    height: 1
                    color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.08)
                }
            }
            Repeater {
                model: view.entries
                Item {
                    id: slot
                    required property var modelData
                    required property int index
                    width: col.width
                    height: modelData.separator ? 9 : 32
                    Rectangle {
                        visible: !!slot.modelData.separator
                        anchors.centerIn: parent
                        width: parent.width - 8
                        height: 1
                        color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.08)
                    }
                    MenuRow {
                        visible: !slot.modelData.separator
                        height: parent.height
                        ui: view.ui
                        image: slot.modelData.icon || ""
                        text: slot.modelData.text || ""
                        enabled: slot.modelData.enabled !== false
                        check: slot.modelData.check || 0
                        checked: !!slot.modelData.checked
                        arrow: !!slot.modelData.submenu
                        selected: view.current === slot.index
                        onClicked: view.activated(slot.index)
                    }
                }
            }
        }
    }
}
