// A popout around a list from Settings (VPN): a title with a Settings link, then the list
// (the default children) in a scrolling area.
import QtQuick

FocusScope {
    id: view

    property var ui: ({})
    property string icon: ""
    property string title: ""
    property string note: ""
    property real maxHeight: 640
    default property alias list: holder.data
    readonly property int pad: 12

    signal settingsRequested()
    signal closeRequested()

    width: 380
    implicitHeight: Math.min(maxHeight, head.height + holder.childrenRect.height + pad * 2 + 10)
    focus: true
    Keys.onEscapePressed: view.closeRequested()

    Panel { ui: view.ui }

    Header {
        id: head
        x: view.pad + 4
        y: view.pad
        width: view.width - view.pad * 2 - 8
        height: 34
        ui: view.ui
        icon: view.icon
        title: view.title
        note: view.note
        link: "Settings"
        onLinkClicked: view.settingsRequested()
    }
    Flickable {
        x: 1
        y: head.y + head.height + 6
        width: view.width - 2
        height: view.height - y - view.pad
        contentWidth: width
        contentHeight: holder.childrenRect.height
        clip: true
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        Item {
            id: holder
            width: parent.width
            height: childrenRect.height
        }
    }
}
