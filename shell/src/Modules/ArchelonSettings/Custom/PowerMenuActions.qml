// Power › Power menu: which actions the power menu offers (click a chip to show or hide
// it), and other systems to restart into once (EFI boot entries, for dual boot).
// SettingsData.powerMenuActions / powerMenuBootEntries; SessionService says what this
// computer supports; BootEntryService reads efibootmgr.
import QtQuick
import qs.Common
import qs.Services
import "../../../Services/BootEntries.js" as BootEntries

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    readonly property var actions: [
        { key: "lock", label: "Lock" },
        { key: "logout", label: "Log out" },
        { key: "switchuser", label: "Switch user" },
        { key: "suspend", label: "Sleep" },
        { key: "hibernate", label: "Hibernate", ok: () => SessionService.hibernateSupported },
        { key: "reboot", label: "Restart" },
        { key: "softreboot", label: "Soft restart", ok: () => SessionService.softRebootSupported },
        { key: "poweroff", label: "Shut down" },
        { key: "restart", label: "Restart the shell" }
    ]
    readonly property var shown: SettingsData.powerMenuActions || []
    readonly property var saved: SettingsData.powerMenuBootEntries || []
    readonly property var addable: BootEntries.pickerOptions(BootEntryService.entries || [], BootEntryService.currentId, saved)
    property bool adding: false

    Component.onCompleted: BootEntryService.refresh()

    function flip(key) {
        const others = shown.filter(a => a !== key);
        SettingsData.set("powerMenuActions", shown.includes(key) ? others : others.concat([key]));
    }

    // The actions, as chips.
    Item {
        width: list.width
        height: chips.y + chips.height + 14
        Text {
            id: caption
            x: 18; y: 12
            text: "Shown in the power menu"
            font.family: list.ui.font
            font.pixelSize: 14
            color: list.ui.text
        }
        Flow {
            id: chips
            x: 18
            y: caption.y + caption.height + 10
            width: list.width - 36
            spacing: 6
            Repeater {
                model: list.actions.filter(a => !a.ok || a.ok())
                Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool on: list.shown.includes(modelData.key)
                    height: 30
                    width: chipText.implicitWidth + (on ? 40 : 24)
                    radius: 15
                    color: on ? Qt.rgba(list.ui.accent.r, list.ui.accent.g, list.ui.accent.b, 0.20)
                         : chipMouse.containsMouse ? Qt.rgba(list.ui.text.r, list.ui.text.g, list.ui.text.b, 0.10)
                         : Qt.rgba(list.ui.text.r, list.ui.text.g, list.ui.text.b, 0.05)
                    Row {
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            visible: chip.on
                            anchors.verticalCenter: parent.verticalCenter
                            text: "check"
                            font.family: list.ui.iconFont
                            font.pixelSize: 16
                            color: list.ui.accent
                        }
                        Text {
                            id: chipText
                            anchors.verticalCenter: parent.verticalCenter
                            text: chip.modelData.label
                            font.family: list.ui.font
                            font.pixelSize: 13
                            color: chip.on ? list.ui.accent : list.ui.muted
                        }
                    }
                    MouseArea { id: chipMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: list.flip(chip.modelData.key) }
                }
            }
        }
    }
    // Other systems to restart into.
    Repeater {
        model: list.saved
        Line {
            required property var modelData
            required property int index
            ui: list.ui
            icon: "restart_alt"
            title: "Restart into " + modelData.label
            detail: "Boot" + modelData.id
            buttons: [{ icon: "delete", key: "remove" }]
            onPressed: key => SettingsData.set("powerMenuBootEntries", list.saved.filter((e, i) => i !== index))
        }
    }
    Line {
        visible: BootEntryService.status === "ready" && list.addable.length > 0
        ui: list.ui
        icon: list.adding ? "expand_less" : "add"
        title: "Add a system to restart into"
        detail: list.adding ? "Pick one below" : "For dual boot: Windows or another Linux"
        onClicked: list.adding = !list.adding
    }
    Repeater {
        model: list.adding && BootEntryService.status === "ready" ? list.addable : []
        Line {
            required property var modelData
            ui: list.ui
            icon: "computer"
            title: modelData.name
            detail: "Boot" + modelData.id
            buttons: [{ label: "Add", key: "add" }]
            onClicked: add()
            onPressed: add()
            function add() {
                SettingsData.set("powerMenuBootEntries", list.saved.concat([{ id: modelData.id, label: modelData.label }]));
                if (list.addable.length <= 1)
                    list.adding = false;
            }
        }
    }
}
