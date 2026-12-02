// The power menu under the bar's power button (replaces Modules/DBar/Popouts/
// PowerMenuPopout). DMSShell creates it in `powerMenuPopoutLoader` and does the action
// asked for (powerActionRequested / lockRequested / switchUserRequested).
import QtQuick
import qs.Common
import qs.Widgets

DPopout {
    id: root

    signal powerActionRequested(string action)
    signal lockRequested
    signal switchUserRequested

    layerNamespace: "archelon:power-menu"
    popupWidth: 260
    popupHeight: contentLoader.item ? contentLoader.item.implicitHeight : 300
    triggerWidth: 40
    positioning: ""
    shouldBeVisible: false
    contentHandlesKeys: true

    PowerActions { id: powerActions }

    onBackgroundClicked: close()
    onOpened: Qt.callLater(() => {
        contentLoader.item?.reset();
        contentLoader.item?.forceActiveFocus();
    })
    onPopoutClosed: contentLoader.item?.reset()

    function run(id) {
        close();
        if (id === "lock")
            lockRequested();
        else if (id === "switchuser")
            switchUserRequested();
        else
            powerActionRequested(id);
    }

    content: Component {
        PowerMenuView {
            ui: powerActions.ui
            note: powerActions.who
            actions: powerActions.list
            confirm: powerActions.confirm
            onChosen: id => root.run(id)
            onCloseRequested: root.close()
        }
    }
}
