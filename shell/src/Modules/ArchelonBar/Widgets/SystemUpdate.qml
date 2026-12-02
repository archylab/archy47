// systemUpdate: how many updates are waiting (accent when there are some); a click opens the
// update popout. hideWhenIdle hides it while up to date.
import QtQuick
import qs.Common
import qs.Services
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth

    // IPC opens the updater here (DMSShellIPC getPreferredBar("systemUpdateButtonRef")).
    Component.onCompleted: root.bar.systemUpdateButtonRef = root
    Component.onDestruction: {
        if (root.bar.systemUpdateButtonRef === root)
            root.bar.systemUpdateButtonRef = null;
    }

    Ref {
        service: SystemUpdateService
    }

    readonly property int count: SystemUpdateService.updateCount
    readonly property bool clean: SystemUpdateService.sysupdateAvailable && count === 0 && !SystemUpdateService.isChecking && !SystemUpdateService.hasError
    shown: !(root.options.hideWhenIdle === true && clean)

    BarCell {
        id: cell
        ui: root.ui
        icon: SystemUpdateService.isChecking ? "sync" : SystemUpdateService.hasError ? "error" : root.count > 0 ? "system_update_alt" : "check_circle"
        text: root.count > 0 ? String(root.count) : ""
        mono: true
        active: root.count > 0
        quiet: root.clean
        tint: SystemUpdateService.hasError ? root.ui.danger : "transparent"
        open: root.openFrom(PopoutService.systemUpdateLoader?.item)
        onClicked: button => root.activate(button)
    }

    function activate(button) {
        root.openPopout({
            loader: PopoutService.systemUpdateLoader,
            triggerSource: "systemUpdate"
        });
    }
}
