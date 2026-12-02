// launcherButton: Beacon's Apps (the old app drawer); right click the Hyprland overview.
import QtQuick
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth

    BarCell {
        id: cell
        ui: root.ui
        icon: "apps"
        open: !!PopoutService.archelonBeacon?.open
        onClicked: button => root.activate(button)
    }

    function activate(button) {
        if (button === Qt.RightButton) {
            const overview = root.bar.hyprlandOverviewLoader?.item;
            if (overview)
                overview.overviewOpen = !overview.overviewOpen;
            return;
        }
        PopoutService.toggleAppDrawer();
    }
}
