// The control centre's display profiles: pick one, or let it choose by what's plugged in.
// Profiles are made in Settings › Displays. DisplayConfigState.
import QtQuick
import qs.Common
import qs.Services
import qs.Modules.DisplayConfig
import "../ArchelonSettings/Custom"

Column {
    id: list
    property var ui: null
    width: parent ? parent.width : 400

    readonly property var all: DisplayConfigState.validatedProfiles || ({})
    readonly property var profiles: Object.keys(all).filter(id => all[id].name).map(id => ({ id: id, name: all[id].name }))
    readonly property bool auto: SettingsData.displayProfileAutoSelect
    readonly property string activeId: SessionData.getActiveDisplayProfile(CompositorService.compositor)

    Switchline {
        ui: list.ui
        label: "Choose by itself"
        detail: list.auto ? "Uses the profile that matches the screens plugged in" : "Off: pick a profile below"
        checked: list.auto
        onToggled: on => {
            SettingsData.displayProfileAutoSelect = on;
            if (!on)
                SessionData.setActiveDisplayProfile(CompositorService.compositor, "");
            SettingsData.saveSettings();
            if (on)
                DisplayConfigState.applyAutoConfig();
        }
    }
    Repeater {
        model: list.profiles
        Line {
            required property var modelData
            ui: list.ui
            icon: "monitor"
            title: modelData.name
            detail: modelData.id === list.activeId ? "In use" : ""
            active: modelData.id === list.activeId
            opacity: list.auto ? 0.5 : 1
            onClicked: if (!list.auto) DisplayConfigState.activateProfile(modelData.id)
        }
    }
}
