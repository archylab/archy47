// idleInhibitor: keep the screen awake (accent while on); right click picks for how long.
import QtQuick
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth

    BarCell {
        id: cell
        ui: root.ui
        icon: "local_cafe"
        active: SessionService.idleInhibited
        quiet: !SessionService.idleInhibited
        open: root.openFrom(PopoutService.durationPopoutLoader?.item)
        onClicked: button => root.activate(button)
    }

    function activate(button) {
        if (button === Qt.RightButton) {
            root.openPopout({
                loader: PopoutService.durationPopoutLoader,
                triggerSource: "idleInhibit",
                screenTrigger: true
            });
            return;
        }
        SessionService.toggleIdleInhibit();
    }
}
