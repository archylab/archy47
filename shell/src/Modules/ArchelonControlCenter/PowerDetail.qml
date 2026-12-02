// The control centre's power modes (power-profiles-daemon): click one to use it.
import QtQuick
import qs.Services
import "../ArchelonSettings/Custom"
import "cc.js" as Cc

Column {
    id: list
    property var ui: null
    width: parent ? parent.width : 400

    Repeater {
        model: PowerProfileWatcher.availableProfiles
        Line {
            required property var modelData
            required property int index
            ui: list.ui
            first: index === 0
            icon: Cc.profileIcon(modelData)
            title: Cc.profileName(modelData)
            detail: Cc.profileNote(modelData)
            active: modelData === PowerProfileWatcher.currentProfile
            onClicked: {
                if (!PowerProfileWatcher.applyProfile(modelData))
                    ToastService.showError("Couldn't change the power mode");
            }
        }
    }
}
