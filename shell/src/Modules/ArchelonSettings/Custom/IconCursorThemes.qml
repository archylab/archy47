// Appearance › Advanced › Icons and cursor: the icon theme (one, or one each for light
// and dark) and the cursor theme and size, each picked from the installed ones (click the
// line); then how the pointer behaves. SettingsData (setIconThemeForMode,
// setIconThemePerMode, setCursorTheme, setCursorSize, cursorSettings).
import QtQuick
import qs.Common
import qs.Services
import "parts"

Column {
    id: themes
    property var row: ({})
    property var ui: null
    property var controller: null

    property string expanded: ""        // "icons" | "cursor"
    property bool editLight: false      // with separate themes: which one the list sets

    width: parent ? parent.width : 400

    Component.onCompleted: {
        SettingsData.detectAvailableIconThemes();
        SettingsData.detectAvailableCursorThemes();
    }

    readonly property var cursor: SettingsData.cursorSettings || ({})
    readonly property bool hypr: CompositorService.isHyprland

    function label(name) { return name === "System Default" ? "System default" : name; }
    function items(list) { return (list || []).map(n => [n, label(n)]); }
    function patchCursor(f) {
        const updated = JSON.parse(JSON.stringify(SettingsData.cursorSettings || {}));
        f(updated);
        SettingsData.set("cursorSettings", updated);
    }

    // ---- icons ----
    Line {
        ui: themes.ui
        first: true
        icon: "category"
        title: "Icons"
        detail: SettingsData.iconThemePerMode ? "Dark: " + themes.label(SettingsData.iconThemeDark) + " · Light: " + themes.label(SettingsData.iconThemeLight)
                                              : themes.label(SettingsData.iconThemeDark)
        buttons: [{ icon: themes.expanded === "icons" ? "expand_less" : "expand_more", key: "more" }]
        onClicked: themes.expanded = themes.expanded === "icons" ? "" : "icons"
        onPressed: key => themes.expanded = themes.expanded === "icons" ? "" : "icons"
    }
    SetToggle {
        visible: themes.expanded === "icons"
        ui: themes.ui
        label: "Different for light and dark"
        checked: SettingsData.iconThemePerMode
        onToggled: on => SettingsData.setIconThemePerMode(on)
    }
    SetChoice {
        visible: themes.expanded === "icons" && SettingsData.iconThemePerMode
        ui: themes.ui
        label: "Choosing for"
        options: [[false, "Dark mode"], [true, "Light mode"]]
        value: themes.editLight
        onChosen: v => themes.editLight = v
    }
    Loader {
        active: themes.expanded === "icons"
        visible: active
        width: themes.width
        sourceComponent: SetPickList {
            readonly property bool light: SettingsData.iconThemePerMode && themes.editLight
            ui: themes.ui
            placeholder: "Search icon themes"
            items: themes.items(SettingsData.availableIconThemes)
            current: light ? SettingsData.iconThemeLight : SettingsData.iconThemeDark
            onPicked: v => SettingsData.setIconThemeForMode(v, light)
        }
    }

    // ---- cursor ----
    Line {
        ui: themes.ui
        icon: "arrow_selector_tool"
        title: "Cursor"
        detail: themes.label(themes.cursor.theme || "System Default") + " · " + (themes.cursor.size || 24) + " px"
        buttons: [{ icon: themes.expanded === "cursor" ? "expand_less" : "expand_more", key: "more" }]
        onClicked: themes.expanded = themes.expanded === "cursor" ? "" : "cursor"
        onPressed: key => themes.expanded = themes.expanded === "cursor" ? "" : "cursor"
    }
    Loader {
        active: themes.expanded === "cursor"
        visible: active
        width: themes.width
        sourceComponent: SetPickList {
            ui: themes.ui
            placeholder: "Search cursor themes"
            items: themes.items(SettingsData.availableCursorThemes)
            current: themes.cursor.theme || "System Default"
            onPicked: v => SettingsData.setCursorTheme(v)
        }
    }
    SetSlider {
        ui: themes.ui
        label: "Cursor size"
        from: 12
        to: 128
        step: 4
        value: themes.cursor.size || 24
        format: v => Math.round(v) + " px"
        onCommitted: v => SettingsData.setCursorSize(Math.round(v))
    }

    // ---- how the pointer behaves ----
    SetToggle {
        visible: themes.hypr
        ui: themes.ui
        label: "Hide while typing"
        checked: !!(themes.cursor.hyprland && themes.cursor.hyprland.hideOnKeyPress)
        onToggled: on => themes.patchCursor(c => {
            c.hyprland = c.hyprland || {};
            c.hyprland.hideOnKeyPress = on;
        })
    }
    SetToggle {
        visible: themes.hypr
        ui: themes.ui
        label: "Hide when using the touchscreen"
        checked: !!(themes.cursor.hyprland && themes.cursor.hyprland.hideOnTouch)
        onToggled: on => themes.patchCursor(c => {
            c.hyprland = c.hyprland || {};
            c.hyprland.hideOnTouch = on;
        })
    }
    SetSlider {
        visible: CompositorService.supportsCursorConfig
        ui: themes.ui
        label: "Hide when still for"
        from: 0
        to: 10
        step: 1
        value: (themes.cursor.hyprland && themes.cursor.hyprland.inactiveTimeout) || 0
        format: v => v <= 0 ? "Never" : Math.round(v) + " s"
        onCommitted: v => themes.patchCursor(c => {
            c.hyprland = c.hyprland || {};
            c.hyprland.inactiveTimeout = Math.round(v);
        })
    }
    SetChoice {
        visible: themes.hypr && HyprlandService.hyprSupports("cursor:warp_on_monitor_change")
        ui: themes.ui
        label: "Move to the focused screen"
        hint: "When focus moves to another screen"
        options: [[-1, "Default"], [0, "Never"], [1, "Yes"], [2, "Always"]]
        value: themes.cursor.hyprland && themes.cursor.hyprland.warpOnMonitorChange !== undefined ? themes.cursor.hyprland.warpOnMonitorChange : -1
        onChosen: v => themes.patchCursor(c => {
            c.hyprland = c.hyprland || {};
            c.hyprland.warpOnMonitorChange = v;
        })
    }
}
