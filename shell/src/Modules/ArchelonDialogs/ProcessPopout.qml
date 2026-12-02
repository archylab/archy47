// The process monitor under the bar's CPU / memory widget. Replaces
// Modules/ProcessList/ProcessListPopout in PopoutService.processListPopoutLoader (the bar
// opens it with PopoutManager like the other popouts): open(), close(), toggle(), show(),
// hide(), prepareForTrigger("cpu" | "memory").
import QtQuick
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.DCommon.Common
import qs.Widgets

DPopout {
    id: root

    layerNamespace: "archelon:process-popout"
    property var triggerScreen: null

    function show() { open(); }
    function hide() { close(); }
    function prepareForTrigger(source) {
        if (source === "memory")
            DgopService.setSortBy("memory");
        else if (source === "cpu" || source === "cpu_temp" || source === "gpu_temp")
            DgopService.setSortBy("cpu");
    }

    popupWidth: 620
    popupHeight: contentLoader.item ? contentLoader.item.implicitHeight : 600
    triggerWidth: 55
    positioning: ""
    screen: triggerScreen
    shouldBeVisible: false
    contentHandlesKeys: true
    onBackgroundClicked: close()
    onShouldBeVisibleChanged: if (shouldBeVisible) Qt.callLater(() => contentLoader.item?.focusInput())

    readonly property var ui: ({
        surface: Theme.surfaceContainer, text: Theme.surfaceText, muted: Theme.surfaceVariantText,
        accent: Theme.primary, onAccent: Theme.primaryText, danger: Theme.error,
        font: Theme.fontFamily, mono: Theme.monoFontFamily, iconFont: Fonts.icons, radius: Theme.cornerRadius
    })

    content: Component {
        Rectangle {
            id: frame
            function focusInput() { panel.focusInput(); }
            width: root.popupWidth
            implicitHeight: panel.implicitHeight
            radius: root.ui.radius
            color: root.ui.surface
            border.width: 1
            border.color: Qt.rgba(root.ui.accent.r, root.ui.accent.g, root.ui.accent.b, 0.55)
            focus: true
            ProcessPanel {
                id: panel
                ui: root.ui
                focus: true
                active: root.shouldBeVisible
                listHeight: 380
                onPressed: root.close()
            }
        }
    }
}
