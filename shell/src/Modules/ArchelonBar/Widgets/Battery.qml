// battery: the charge (an icon and the percentage), when there is a battery. A click opens
// the battery popout, right click cycles the power profile, the wheel sets the brightness.
import QtQuick
import qs.Common
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth
    shown: BatteryService.batteryAvailable

    Component.onCompleted: BatteryService.addRef()
    Component.onDestruction: BatteryService.removeRef()

    readonly property bool low: BatteryService.isLowBattery && !BatteryService.isCharging
    readonly property bool showPercent: root.opt("showBatteryPercent") && !(root.opt("showBatteryPercentOnlyOnBattery") && BatteryService.isPluggedIn)
    readonly property string time: root.opt("showBatteryTime") && !(root.opt("showBatteryTimeOnlyOnBattery") && BatteryService.isPluggedIn) ? BatteryService.formatTimeRemaining() : ""

    BarCell {
        id: cell
        ui: root.ui
        icon: BatteryService.getBatteryIcon()
        text: [root.showPercent ? BatteryService.displayBatteryLevelText + "%" : "", root.time].filter(t => t).join(" · ")
        mono: true
        tint: root.low ? root.ui.danger : "transparent"
        open: root.openFrom(PopoutService.batteryPopoutLoader?.item)
        onClicked: button => root.activate(button)
        onWheel: event => {
            if (!BrightnessService.brightnessAvailable || event.angleDelta.y === 0)
                return;
            const level = BrightnessService.brightnessLevel + (event.angleDelta.y > 0 ? 5 : -5);
            BrightnessService.setBrightness(Math.max(0, Math.min(100, level)), "", false);
        }
    }

    function activate(button) {
        if (button === Qt.RightButton) {
            if (PowerProfileWatcher.available)
                PowerProfileWatcher.cycleProfile();
            else
                ToastService.showError(I18n.tr("power-profiles-daemon not available"));
            return;
        }
        root.openPopout({
            loader: PopoutService.batteryPopoutLoader,
            triggerSource: "battery"
        });
    }
}
