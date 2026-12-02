// Archelon's control centre: how it looks. Plain QtQuick: everything it shows comes in as
// properties and what you do goes out as signals, so it renders anywhere (the preview in
// tests/controlcenter-preview included). ArchelonControlCenter.qml fills it from the
// services and does what it asks.
//
// Top to bottom: you (picture, name) with Settings, Lock and Power; the quick toggles;
// the sliders (volume, microphone, brightness); what's playing; the battery. A tile's or
// slider's arrow swaps the panel for that list (networks, devices, outputs) in place;
// the back arrow or Esc comes back.
import QtQuick

FocusScope {
    id: view

    // Colours and fonts: { surface, alpha, text, muted, accent, onAccent, danger, font,
    // mono, iconFont, radius }. The Settings lists reuse the same keys.
    property var ui: ({
        surface: "#141012", alpha: 0.96, text: "#f0dede", muted: "#9c8b8d", accent: "#0ea5e9",
        onAccent: "#ffffff", danger: "#ff6b6b", font: "Inter", mono: "monospace",
        iconFont: "Material Symbols Rounded", radius: 2
    })
    property var user: ({})         // { name, sub, image, initial }
    property var tiles: []          // QuickTile.tile entries
    property var levels: []         // LevelRow.level entries
    property var media: null        // MediaStrip.media, or null when nothing plays
    property var battery: null      // { icon, text, detail, low } or null without one
    property string section: ""     // the list shown in place of the panel ("" for none)
    // What to show for `section`: { title, source (QML url), props, settings (a Settings
    // page to offer, or "") }. The owner hands it in; the view only loads it.
    property var detail: null
    property real maxHeight: 900
    readonly property int pad: 12

    signal tileToggled(string id)
    signal openSection(string id)       // "" goes back to the panel
    signal levelMoved(string id, real value)
    signal levelIcon(string id)
    signal mediaCommand(string what)
    signal headerAction(string what)    // "settings", "lock", "power"
    signal settingsPage(string where)   // a detail's "Open in Settings"
    signal closeRequested()

    width: 400
    implicitHeight: Math.min(maxHeight, section !== "" ? detailPage.implicitHeight : mainPage.implicitHeight)
    focus: true

    Keys.onEscapePressed: event => {
        if (view.section !== "")
            view.openSection("");
        else
            view.closeRequested();
        event.accepted = true;
    }

    Rectangle {
        anchors.fill: parent
        radius: view.ui.radius
        color: Qt.rgba(view.ui.surface.r, view.ui.surface.g, view.ui.surface.b, view.ui.alpha ?? 1)
        border.width: 1
        border.color: Qt.rgba(view.ui.accent.r, view.ui.accent.g, view.ui.accent.b, 0.55)
    }

    Item {
        anchors.fill: parent
        anchors.margins: 1
        clip: true

        // ---- The panel ----
        Item {
            id: mainPage
            width: parent.width
            height: parent.height
            implicitHeight: col.implicitHeight + view.pad * 2 + 2
            readonly property bool shown: view.section === ""
            opacity: shown ? 1 : 0
            x: shown ? 0 : -16
            visible: opacity > 0
            enabled: shown
            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

            Column {
                id: col
                x: view.pad
                y: view.pad
                width: parent.width - view.pad * 2
                spacing: 12

                // You, and Settings / Lock / Power.
                Item {
                    width: parent.width
                    height: 40
                    Rectangle {
                        id: avatar
                        width: 36
                        height: 36
                        anchors.verticalCenter: parent.verticalCenter
                        radius: view.ui.radius
                        color: Qt.rgba(view.ui.accent.r, view.ui.accent.g, view.ui.accent.b, 0.18)
                        clip: true
                        Text {
                            anchors.centerIn: parent
                            visible: picture.status !== Image.Ready
                            text: view.user.initial || "person"
                            font.family: view.user.initial ? view.ui.font : view.ui.iconFont
                            font.pixelSize: view.user.initial ? 16 : 22
                            font.weight: Font.DemiBold
                            color: view.ui.accent
                        }
                        Image {
                            id: picture
                            anchors.fill: parent
                            source: view.user.image || ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize: Qt.size(72, 72)
                            visible: status === Image.Ready
                        }
                    }
                    Column {
                        anchors.left: avatar.right
                        anchors.leftMargin: 10
                        anchors.right: actions.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        Text {
                            width: parent.width
                            text: view.user.name || ""
                            font.family: view.ui.font
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: view.ui.text
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            visible: !!view.user.sub
                            text: view.user.sub || ""
                            font.family: view.ui.font
                            font.pixelSize: 12
                            color: view.ui.muted
                            elide: Text.ElideRight
                        }
                    }
                    Row {
                        id: actions
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        IconButton { ui: view.ui; icon: "settings"; tip: "Settings"; onClicked: view.headerAction("settings") }
                        IconButton { ui: view.ui; icon: "lock"; tip: "Lock"; onClicked: view.headerAction("lock") }
                        IconButton { ui: view.ui; icon: "power_settings_new"; tip: "Power"; tint: view.ui.danger; onClicked: view.headerAction("power") }
                    }
                }

                // Quick toggles, two to a row.
                Grid {
                    id: grid
                    width: parent.width
                    columns: 2
                    spacing: 6
                    visible: view.tiles.length > 0
                    // By count, so a changed value updates a tile instead of rebuilding it.
                    Repeater {
                        model: view.tiles.length
                        QuickTile {
                            required property int index
                            ui: view.ui
                            tile: view.tiles[index] || ({})
                            width: (grid.width - grid.spacing) / 2
                            onToggled: view.tileToggled(tile.id)
                            onOpened: view.openSection(tile.detail)
                        }
                    }
                }

                // Sliders.
                Column {
                    width: parent.width
                    spacing: 2
                    visible: view.levels.length > 0
                    // By count: a slider being dragged must survive the value it sets.
                    Repeater {
                        model: view.levels.length
                        LevelRow {
                            required property int index
                            ui: view.ui
                            level: view.levels[index] || ({})
                            width: parent.width
                            onMoved: v => view.levelMoved(level.id, v)
                            onIconClicked: view.levelIcon(level.id)
                            onOpened: view.openSection(level.detail)
                        }
                    }
                }

                MediaStrip {
                    width: parent.width
                    visible: !!view.media
                    ui: view.ui
                    media: view.media || ({})
                    onCommand: what => view.mediaCommand(what)
                }

                // Battery.
                Item {
                    width: parent.width
                    height: 26
                    visible: !!view.battery
                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.08)
                    }
                    Text {
                        id: batIcon
                        x: 6
                        anchors.bottom: parent.bottom
                        text: view.battery ? view.battery.icon : ""
                        font.family: view.ui.iconFont
                        font.pixelSize: 18
                        color: view.battery && view.battery.low ? view.ui.danger : view.ui.text
                    }
                    Text {
                        anchors.left: batIcon.right
                        anchors.leftMargin: 8
                        anchors.verticalCenter: batIcon.verticalCenter
                        text: view.battery ? view.battery.text : ""
                        font.family: view.ui.mono
                        font.pixelSize: 13
                        color: view.battery && view.battery.low ? view.ui.danger : view.ui.text
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: batIcon.verticalCenter
                        text: view.battery ? (view.battery.detail || "") : ""
                        font.family: view.ui.font
                        font.pixelSize: 12
                        color: view.ui.muted
                    }
                }
            }
        }

        // ---- A list in place of the panel ----
        Item {
            id: detailPage
            width: parent.width
            height: parent.height
            readonly property bool shown: view.section !== ""
            // The last detail stays while it fades out.
            property var held: null
            readonly property real bodyHeight: loader.item ? loader.item.implicitHeight : 0
            implicitHeight: view.pad * 2 + 2 + head.height + 6 + Math.min(bodyHeight, view.maxHeight - view.pad * 2 - head.height - 8)
            opacity: shown ? 1 : 0
            x: shown ? 0 : 16
            visible: opacity > 0
            enabled: shown
            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            onOpacityChanged: if (opacity === 0 && !shown) held = null

            Connections {
                target: view
                function onDetailChanged() { detailPage.take(); }
            }
            Component.onCompleted: take()
            function take() {
                if (!view.detail)
                    return;
                held = view.detail;
                loader.setSource(view.detail.source, Object.assign({ ui: view.ui }, view.detail.props || {}));
            }
            onHeldChanged: if (!held) loader.source = ""

            Item {
                id: head
                x: view.pad
                y: view.pad
                width: parent.width - view.pad * 2
                height: 34
                IconButton {
                    id: back
                    ui: view.ui
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "arrow_back"
                    tip: "Back"
                    onClicked: view.openSection("")
                }
                Text {
                    anchors.left: back.right
                    anchors.leftMargin: 8
                    anchors.right: more.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: detailPage.held ? detailPage.held.title : ""
                    font.family: view.ui.font
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: view.ui.text
                    elide: Text.ElideRight
                }
                Rectangle {
                    id: more
                    visible: !!(detailPage.held && detailPage.held.settings)
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: 28
                    width: moreText.implicitWidth + 20
                    radius: view.ui.radius
                    color: moreMouse.containsMouse ? Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.12)
                                                   : Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.06)
                    Text {
                        id: moreText
                        anchors.centerIn: parent
                        text: "Settings"
                        font.family: view.ui.font
                        font.pixelSize: 12
                        color: view.ui.text
                    }
                    MouseArea {
                        id: moreMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.settingsPage(detailPage.held.settings)
                    }
                }
            }
            Flickable {
                id: flick
                x: 0
                y: head.y + head.height + 6
                width: parent.width
                height: parent.height - y - view.pad
                contentWidth: width
                contentHeight: detailPage.bodyHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height
                Loader {
                    id: loader
                    width: flick.width
                }
            }
        }
    }
}
