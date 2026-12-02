// The notification centre: Do not disturb, then everything kept, one group per app.
// Plain QtQuick like the card; ArchelonNotificationCenter.qml fills it from the service.
pragma ComponentBehavior: Bound
import QtQuick

FocusScope {
    id: view

    property var ui: ({})
    property real summarySize: 13
    property real bodySize: 13
    // notif.centre() groups, each item also carrying {timeText, appIconUrl, imageUrl, actions, canReply}.
    property var groups: []
    property bool dnd: false
    property string dndStatus: ""   // "until 14:00", or ""
    property real maxHeight: 640
    property var openGroups: ({})   // group key -> showing all its items

    signal dismiss(var item)
    signal clearGroup(string key)
    signal clearAll()
    signal setDnd(bool on)
    signal action(var item, string id)
    signal replied(var item, string text)
    signal openSettings()
    signal close()

    readonly property int total: groups.reduce((n, g) => n + g.items.length, 0)
    readonly property int folded: 3     // items a group shows before "Show n more"

    implicitWidth: 400
    implicitHeight: Math.min(maxHeight, head.height + 1 + (total ? list.contentHeight + 16 : empty.height))

    function c(name, fallback) { return ui && ui[name] !== undefined ? ui[name] : fallback; }

    Keys.onEscapePressed: view.close()

    // Title, Do not disturb, clear all.
    Item {
        id: head
        width: parent.width
        height: 88

        Text {
            x: 16; y: 14
            text: view.total ? "Notifications  " : "Notifications"
            font.family: view.c("font", "Inter")
            font.pixelSize: 15
            font.weight: Font.DemiBold
            color: view.c("text", "#f0dede")
            Text {
                anchors.left: parent.right
                anchors.baseline: parent.baseline
                visible: view.total > 0
                text: view.total
                font.family: view.c("font", "Inter")
                font.pixelSize: 13
                color: view.c("quiet", "#9c8b8d")
            }
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 10
            y: 10
            spacing: 2
            HeadButton {
                visible: view.total > 0
                label: "Clear all"
                onHit: view.clearAll()
            }
            HeadButton {
                glyph: "settings"
                onHit: view.openSettings()
            }
        }

        // Do not disturb, as a row with a switch.
        Rectangle {
            x: 10
            y: 44
            width: parent.width - 20
            height: 36
            radius: view.c("radius", 2)
            color: dndHover.hovered ? Qt.rgba(1, 1, 1, 0.04) : "transparent"
            HoverHandler { id: dndHover }
            MouseArea { anchors.fill: parent; onClicked: view.setDnd(!view.dnd) }
            Text {
                id: dndIcon
                x: 6
                anchors.verticalCenter: parent.verticalCenter
                text: view.dnd ? "do_not_disturb_on" : "do_not_disturb_off"
                font.family: view.c("icons", "Material Symbols Rounded")
                font.pixelSize: 18
                color: view.dnd ? view.c("accent", "#0ea5e9") : view.c("quiet", "#9c8b8d")
            }
            Text {
                anchors.left: dndIcon.right
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: "Do not disturb"
                font.family: view.c("font", "Inter")
                font.pixelSize: 13
                color: view.c("text", "#f0dede")
                Text {
                    anchors.left: parent.right
                    anchors.leftMargin: 8
                    anchors.baseline: parent.baseline
                    visible: view.dnd && view.dndStatus !== ""
                    text: view.dndStatus
                    font.family: view.c("font", "Inter")
                    font.pixelSize: 12
                    color: view.c("quiet", "#9c8b8d")
                }
            }
            // The switch: a track and a knob, accent when on.
            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 32; height: 18
                radius: view.c("radius", 2)
                color: view.dnd ? view.c("accent", "#0ea5e9") : "transparent"
                border.width: 1
                border.color: view.dnd ? view.c("accent", "#0ea5e9") : view.c("quiet", "#9c8b8d")
                Rectangle {
                    width: 12; height: 12
                    radius: Math.max(0, view.c("radius", 2) - 1)
                    anchors.verticalCenter: parent.verticalCenter
                    x: view.dnd ? parent.width - width - 3 : 3
                    color: view.dnd ? view.c("surface", "#141012") : view.c("quiet", "#9c8b8d")
                    Behavior on x { NumberAnimation { duration: view.c("ms", 140) } }
                }
            }
        }
    }

    Rectangle {
        y: head.height
        x: 10
        width: parent.width - 20
        height: 1
        color: view.c("hair", "#26ffffff")
    }

    // Nothing kept.
    Column {
        id: empty
        visible: view.total === 0
        y: head.height + 1
        width: parent.width
        height: 140
        topPadding: 36
        spacing: 8
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "notifications_none"
            font.family: view.c("icons", "Material Symbols Rounded")
            font.pixelSize: 28
            color: view.c("quiet", "#9c8b8d")
            opacity: 0.6
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Nothing new"
            font.family: view.c("font", "Inter")
            font.pixelSize: 13
            color: view.c("quiet", "#9c8b8d")
        }
    }

    // The groups.
    Flickable {
        id: list
        visible: view.total > 0
        y: head.height + 9
        width: parent.width
        height: view.height - y - 8
        contentHeight: groupsCol.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: groupsCol
            x: 10
            width: list.width - 20
            spacing: 8

            Repeater {
                model: view.groups
                delegate: Rectangle {
                    id: group
                    required property var modelData
                    readonly property bool open: !!view.openGroups[modelData.key]
                    readonly property var shown: open ? modelData.items : modelData.items.slice(0, view.folded)
                    width: groupsCol.width
                    height: groupCol.implicitHeight
                    radius: view.c("radius", 2)
                    color: "transparent"
                    border.width: 1
                    border.color: view.c("hair", "#26ffffff")

                    Column {
                        id: groupCol
                        width: parent.width

                        // The app, how many, clear this app.
                        Item {
                            width: parent.width
                            height: 34
                            Image {
                                id: gIcon
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16; height: 16
                                source: group.modelData.items[0].appIconUrl || ""
                                sourceSize: Qt.size(32, 32)
                                visible: status === Image.Ready
                            }
                            Text {
                                x: 12
                                anchors.verticalCenter: parent.verticalCenter
                                visible: !gIcon.visible
                                text: "notifications"
                                font.family: view.c("icons", "Material Symbols Rounded")
                                font.pixelSize: 15
                                color: view.c("quiet", "#9c8b8d")
                            }
                            Text {
                                x: 36
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 36 - 40
                                elide: Text.ElideRight
                                text: group.modelData.app + (group.modelData.items.length > 1 ? "  ·  " + group.modelData.items.length : "")
                                font.family: view.c("font", "Inter")
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: view.c("text", "#f0dede")
                            }
                            HeadButton {
                                anchors.right: parent.right
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                glyph: "clear_all"
                                onHit: view.clearGroup(group.modelData.key)
                            }
                        }

                        Repeater {
                            model: group.shown
                            delegate: Column {
                                id: entry
                                required property var modelData
                                required property int index
                                width: groupCol.width
                                Rectangle {
                                    visible: entry.index > 0
                                    x: 12
                                    width: parent.width - 24
                                    height: 1
                                    color: view.c("hair", "#26ffffff")
                                }
                                NotificationCardView {
                                    width: parent.width
                                    ui: view.ui
                                    framed: false
                                    showApp: false
                                    summarySize: view.summarySize
                                    bodySize: view.bodySize
                                    time: entry.modelData.timeText || ""
                                    image: entry.modelData.imageUrl || ""
                                    summary: entry.modelData.summary
                                    body: entry.modelData.richBody || ""
                                    urgency: entry.modelData.urgency
                                    actions: entry.modelData.actions || []
                                    canReply: !!entry.modelData.canReply
                                    expanded: true
                                    onClosed: view.dismiss(entry.modelData)
                                    onAction: id => view.action(entry.modelData, id)
                                    onReplied: text => view.replied(entry.modelData, text)
                                }
                            }
                        }

                        // "Show 4 more" / "Show less".
                        Text {
                            visible: group.modelData.items.length > view.folded
                            x: 12
                            height: 30
                            verticalAlignment: Text.AlignVCenter
                            text: group.open ? "Show less" : "Show " + (group.modelData.items.length - view.folded) + " more"
                            font.family: view.c("font", "Inter")
                            font.pixelSize: 12
                            color: moreHover.hovered ? view.c("text", "#f0dede") : view.c("quiet", "#9c8b8d")
                            HoverHandler { id: moreHover }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    const o = Object.assign({}, view.openGroups);
                                    o[group.modelData.key] = !group.open;
                                    view.openGroups = o;
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // A quiet text-or-icon button for the header rows.
    component HeadButton: Rectangle {
        id: hb
        property string label: ""
        property string glyph: ""
        signal hit()
        width: (label ? lbl.implicitWidth + 16 : 28)
        height: 26
        radius: view.c("radius", 2)
        color: hbHover.hovered ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
        Text {
            id: lbl
            anchors.centerIn: parent
            text: hb.label || hb.glyph
            font.family: hb.label ? view.c("font", "Inter") : view.c("icons", "Material Symbols Rounded")
            font.pixelSize: hb.label ? 12 : 17
            color: hbHover.hovered ? view.c("text", "#f0dede") : view.c("quiet", "#9c8b8d")
        }
        HoverHandler { id: hbHover }
        MouseArea { anchors.fill: parent; onClicked: hb.hit() }
    }
}
