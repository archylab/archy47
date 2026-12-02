// Toasts (ToastService.showInfo / showWarning / showError): a small card under the top
// edge, in the middle; errors and ones with details stay until closed, the rest go by
// themselves (ToastService's timer). Replaces Modules/Toast.qml.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.DCommon.Common
import "views"

Variants {
    model: SettingsData.getFilteredScreens("toast")

    PanelWindow {
        id: win
        required property var modelData
        screen: modelData
        property bool expanded: false

        readonly property bool wanted: ToastService.toastVisible
        visible: wanted || fade.running
        onWantedChanged: if (!wanted) expanded = false

        anchors.top: true
        margins.top: Math.max(8, SettingsData.dankIslandEdgeOffset(modelData, "top") + 8, Theme.barHeight + 8)
        implicitWidth: card.width + 4
        implicitHeight: card.height + 4
        exclusiveZone: -1
        color: "transparent"
        WlrLayershell.namespace: "archelon:toast"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        readonly property var ui: ({
            surface: Theme.surfaceContainer, text: Theme.surfaceText, muted: Theme.surfaceVariantText,
            accent: Theme.primary, onAccent: Theme.primaryText, danger: Theme.error,
            font: Theme.fontFamily, mono: Theme.monoFontFamily, iconFont: Fonts.icons, radius: Theme.cornerRadius
        })

        ToastView {
            id: card
            x: 2
            y: 2
            ui: win.ui
            message: ToastService.currentMessage
            details: ToastService.currentDetails
            command: ToastService.currentCommand
            level: ToastService.currentLevel
            closable: ToastService.currentLevel === ToastService.levelError || ToastService.isStickyCategory(ToastService.currentCategory)
            expanded: win.expanded
            maxWidth: Math.min(640, (win.modelData ? win.modelData.width : 1200) - 48)
            opacity: win.wanted ? 1 : 0
            Behavior on opacity { NumberAnimation { id: fade; duration: 140 } }
            onDismissed: ToastService.hideToast()
            onToggled: {
                win.expanded = !win.expanded;
                if (win.expanded)
                    ToastService.stopTimer();
                else
                    ToastService.restartTimer();
            }
            onCopyDetails: Quickshell.execDetached(["wl-copy", ToastService.currentDetails])
        }
    }
}
