// clipboard: clipboard history (recent items; right click: the saved ones).
import QtQuick
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth

    BarCell {
        id: cell
        ui: root.ui
        icon: "content_paste"
        open: !!PopoutService.clipboardHistoryModal?.shouldBeVisible
        onClicked: button => root.activate(button)
    }

    // Left click: recent things; right click: the pinned ones.
    function activate(button) {
        const history = PopoutService.clipboardHistoryModal;
        if (!history)
            return;
        if (history.shouldBeVisible) {
            history.hide();
            return;
        }
        history.activeTab = button === Qt.RightButton ? "saved" : "recents";
        history.show();
    }
}
