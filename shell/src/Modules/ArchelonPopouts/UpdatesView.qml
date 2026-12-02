// Updates: Archelon's own (archelon-update --status: the release, fixes waiting) and the
// package updates the bar counts, with Update now (archelon-update in a terminal). Plain
// QtQuick (ArchelonUpdates.qml fills it).
import QtQuick

FocusScope {
    id: view

    property var ui: ({})
    // archelon-update --status, read: { state: "on" | "warn" | "", title, lines: [...], notes }
    property var status: ({ state: "", title: "Checking…", lines: [] })
    // The package check: { checking, error, count, names: [...] }
    property var packages: ({})
    readonly property int pad: 14

    signal updateNow()
    signal checkAgain()
    signal notesRequested()
    signal settingsRequested()
    signal closeRequested()

    width: 360
    implicitHeight: col.implicitHeight + pad * 2 + 2
    focus: true
    Keys.onEscapePressed: view.closeRequested()

    Panel { ui: view.ui }

    Column {
        id: col
        x: view.pad
        y: view.pad
        width: view.width - view.pad * 2
        spacing: 10

        Item {
            width: parent.width
            height: 30
            Rectangle {
                id: dot
                width: 10
                height: 10
                radius: 5
                anchors.verticalCenter: parent.verticalCenter
                color: view.status.state === "on" ? "#22c55e" : view.status.state === "warn" ? "#f59e0b" : Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.3)
            }
            Text {
                anchors.left: dot.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: view.status.title || ""
                font.family: view.ui.font
                font.pixelSize: 15
                font.weight: Font.DemiBold
                color: view.ui.text
                elide: Text.ElideRight
            }
        }
        Repeater {
            model: view.status.lines || []
            Text {
                required property string modelData
                width: col.width
                text: modelData
                wrapMode: Text.WordWrap
                font.family: view.ui.font
                font.pixelSize: 13
                color: view.ui.muted
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.08)
        }

        // Packages.
        Item {
            width: parent.width
            height: 22
            Text {
                id: pkgIcon
                anchors.verticalCenter: parent.verticalCenter
                text: view.packages.checking ? "sync" : view.packages.error ? "error" : "inventory_2"
                font.family: view.ui.iconFont
                font.pixelSize: 18
                color: view.packages.error ? view.ui.danger : view.ui.muted
            }
            Text {
                anchors.left: pkgIcon.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: view.packages.available === false ? "Package update checks aren't available"
                    : view.packages.checking ? "Looking for package updates…"
                    : view.packages.error ? "Couldn't check packages: " + view.packages.error
                    : view.packages.count > 0 ? view.packages.count + (view.packages.count === 1 ? " package update" : " package updates")
                    : "Packages are up to date"
                font.family: view.ui.font
                font.pixelSize: 13
                color: view.packages.error ? view.ui.danger : view.ui.text
                elide: Text.ElideRight
            }
        }
        Text {
            visible: (view.packages.names || []).length > 0 && !view.packages.checking
            width: parent.width
            text: (view.packages.names || []).slice(0, 12).join(", ") + ((view.packages.names || []).length > 12 ? " and " + ((view.packages.names || []).length - 12) + " more" : "")
            wrapMode: Text.WordWrap
            maximumLineCount: 4
            elide: Text.ElideRight
            font.family: view.ui.mono
            font.pixelSize: 12
            color: view.ui.muted
        }

        Flow {
            width: parent.width
            spacing: 6
            TextButton { ui: view.ui; primary: true; icon: "system_update_alt"; text: "Update now"; onClicked: view.updateNow() }
            TextButton { ui: view.ui; icon: "refresh"; text: "Check again"; onClicked: view.checkAgain() }
            TextButton { ui: view.ui; visible: !!view.status.notes; text: "What's new"; onClicked: view.notesRequested() }
            TextButton { ui: view.ui; icon: "settings"; text: "Settings"; onClicked: view.settingsRequested() }
        }
        Text {
            width: parent.width
            text: "Update now runs archelon-update in a terminal: it takes the new Archelon release, upgrades every package and applies the fixes."
            wrapMode: Text.WordWrap
            font.family: view.ui.font
            font.pixelSize: 11
            color: view.ui.muted
        }
    }
}
