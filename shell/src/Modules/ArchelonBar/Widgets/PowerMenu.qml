// powerMenuButton: the power menu (lock, sleep, restart, shut down).
import QtQuick
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth

    BarCell {
        id: cell
        ui: root.ui
        icon: "power_settings_new"
        open: root.openFrom(PopoutService.powerMenuPopoutLoader?.item)
        onClicked: button => root.activate(button)
    }

    function activate(button) {
        root.openPopout({
            loader: PopoutService.powerMenuPopoutLoader,
            triggerSource: "powerMenu"
        });
    }
}
