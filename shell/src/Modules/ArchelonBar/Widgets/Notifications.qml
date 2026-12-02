// notificationButton: the notification centre. A dot while there are notifications, the
// bell crossed out (accent) in do not disturb; right click picks how long to stay quiet,
// middle click turns do not disturb on or off.
import QtQuick
import qs.Common
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth

    BarCell {
        id: cell
        ui: root.ui
        icon: SessionData.doNotDisturb ? "notifications_off" : "notifications"
        active: SessionData.doNotDisturb
        dot: !SessionData.doNotDisturb && NotificationService.notifications.length > 0
        open: root.openFrom(PopoutService.notificationCenterLoader?.item) || root.openFrom(PopoutService.durationPopoutLoader?.item)
        onClicked: button => root.activate(button)
    }

    function activate(button) {
        if (button === Qt.MiddleButton) {
            SessionData.setDoNotDisturb(!SessionData.doNotDisturb);
            return;
        }
        root.openPopout(button === Qt.RightButton ? {
            loader: PopoutService.durationPopoutLoader,
            triggerSource: "dndDuration",
            screenTrigger: true
        } : {
            loader: PopoutService.notificationCenterLoader,
            triggerSource: "notifications",
            screenTrigger: true
        });
    }
}
