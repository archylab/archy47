// Archelon Bar: one bar config (SettingsData.barConfigs), shown on each screen it covers.
// ShellCore makes one of these per enabled config. The screens and the room each window
// takes come from ShellLayout (which hears about this bar through bar.js layoutConfig), so
// the bar, its exclusive zone and everything that sizes itself around it agree.
// IPC and BarWidgetService find the windows here as `barVariants.instances`, the same
// shape the old DMS bar had.
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "bar.js" as Bar

Item {
    id: root

    required property var barConfig
    property var hyprlandOverviewLoader: null

    property alias barVariants: barVariants
    // Kept for callers of the old bar (DMSShellIPC toggleReveal); this bar never hides for fullscreen itself.
    readonly property bool fullscreenAutoHide: false
    property bool systemTrayMenuOpen: false

    // BarWidgetService.dankBarItems is how others reach a bar's windows by config id.
    property string _registeredId: ""
    function register() {
        const id = barConfig?.id ?? "";
        if (id === _registeredId)
            return;
        BarWidgetService.unregisterDankBarItem(_registeredId, root);
        _registeredId = id;
        BarWidgetService.registerDankBarItem(id, root);
    }
    onBarConfigChanged: register()
    Component.onCompleted: register()
    Component.onDestruction: BarWidgetService.unregisterDankBarItem(_registeredId, root)

    // The screens where the layout gives this bar a row (not the Island's).
    readonly property var screens: Bar.isBar(barConfig) ? ShellLayout.realScreens.filter(screen => {
        const instance = ShellLayout.forConfig(screen, barConfig.id);
        return !!instance && instance.kind !== "island";
    }) : []

    Variants {
        id: barVariants
        model: root.screens

        delegate: ArchelonBarWindow {
            barConfig: root.barConfig
            rootBar: root
        }
    }
}
