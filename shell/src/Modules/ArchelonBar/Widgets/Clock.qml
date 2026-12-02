// clock: the date (quiet) and the time; a click opens Today (ArchelonPopouts/ArchelonToday)
// (or what clockClickAction says: settings, a command, nothing).
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth

    // IPC opens Today under the clock (DMSShellIPC getPreferredBar("clockButtonRef")).
    Component.onCompleted: root.bar.clockButtonRef = root
    Component.onDestruction: {
        if (root.bar.clockButtonRef === root)
            root.bar.clockButtonRef = null;
    }

    SystemClock {
        id: clock
        precision: SettingsData.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    readonly property bool dateFirst: root.opt("clockDateOrder") === "dateFirst"
    readonly property string timeText: clock.date.toLocaleTimeString(I18n.locale(), SettingsData.getEffectiveTimeFormat())
    readonly property string dateText: root.opt("clockCompactMode") ? "" : clock.date.toLocaleDateString(I18n.locale(), SettingsData.getEffectiveDateFormat())

    BarCell {
        id: cell
        ui: root.ui
        note: root.dateFirst ? root.dateText : ""
        text: root.timeText
        after: root.dateFirst ? "" : root.dateText
        mono: true
        open: root.openFrom(PopoutService.dankDashPopoutLoader?.item)
        onClicked: button => root.activate(button)
    }

    function activate(button) {
        const action = root.opt("clockClickAction");
        if (action === "none")
            return;
        if (action === "settings") {
            PopoutService.focusOrToggleSettingsWithTab("time_weather");
            return;
        }
        if (action === "command") {
            const command = root.opt("clockClickCommand");
            if (command)
                Quickshell.execDetached(["sh", "-c", command]);
            return;
        }
        const tabId = "overview";
        root.openPopout({
            loader: PopoutService.dankDashPopoutLoader,
            triggerSource: root.bar.barId + "-" + root.section + "-" + tabId,
            screenTrigger: true,
            prepare: popout => popout.requestTab(tabId)
        });
    }
}
