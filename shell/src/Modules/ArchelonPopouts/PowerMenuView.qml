// The power menu: lock, sleep, restart, shut down, log out (what Settings › Power › Power
// menu lists). With confirmation on, the first click arms an action and a second one
// within a few seconds does it. Keys: the arrows and Enter, or an action's letter.
// Plain QtQuick (ArchelonPowerMenu.qml / ArchelonPowerMenuModal.qml fill it).
import QtQuick
import "popouts.js" as P

FocusScope {
    id: view

    property var ui: ({})
    property var actions: []        // [{ id, label, icon, key, danger }]
    property bool confirm: true
    property int confirmMs: 4000
    property string title: "Power"
    property string note: ""
    property string armed: ""
    property int current: -1
    readonly property int pad: 10

    signal chosen(string id)
    signal closeRequested()

    width: 260
    implicitHeight: col.implicitHeight + pad * 2 + 2
    focus: true

    function reset() {
        armed = "";
        current = -1;
        armTimer.stop();
    }
    function press(a) {
        if (!a)
            return;
        if (view.confirm && P.needsConfirm(a.id) && view.armed !== a.id) {
            view.armed = a.id;
            armTimer.restart();
            return;
        }
        view.armed = "";
        armTimer.stop();
        view.chosen(a.id);
    }

    Timer {
        id: armTimer
        interval: view.confirmMs
        onTriggered: view.armed = ""
    }
    // The bar that runs out while an action is armed.
    property real remaining: 0
    NumberAnimation on remaining {
        id: drain
        running: view.armed !== ""
        from: 1
        to: 0
        duration: view.confirmMs
    }
    onArmedChanged: if (armed !== "") drain.restart()

    Keys.onPressed: event => {
        const n = view.actions.length;
        if (event.key === Qt.Key_Escape) {
            if (view.armed !== "")
                view.armed = "";
            else
                view.closeRequested();
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
            view.current = (view.current + 1) % n;
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
            view.current = (view.current - 1 + n) % n;
        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && view.current >= 0) {
            view.press(view.actions[view.current]);
        } else {
            const t = (event.text || "").toUpperCase();
            const i = t ? view.actions.findIndex(a => a.key === t) : -1;
            if (i < 0)
                return;
            view.current = i;
            view.press(view.actions[i]);
        }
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
            height: view.note ? 40 : 30
            ui: view.ui
            title: view.title
            note: view.note
        }
        Item { width: 1; height: 2 }
        Repeater {
            model: view.actions
            MenuRow {
                required property var modelData
                required property int index
                readonly property bool isArmed: view.armed === modelData.id
                ui: view.ui
                icon: modelData.icon
                text: isArmed ? "Click again to " + modelData.label.charAt(0).toLowerCase() + modelData.label.slice(1) : modelData.label
                detail: isArmed ? "" : (modelData.key || "")
                mono: true
                danger: isArmed || !!modelData.danger
                selected: view.current === index
                progress: isArmed ? view.remaining : -1
                onClicked: view.press(modelData)
            }
        }
    }
}
