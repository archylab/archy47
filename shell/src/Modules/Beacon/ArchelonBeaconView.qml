// Beacon: how it looks. Plain QtQuick (colours, fonts and rows come in as
// properties) so it renders anywhere; ArchelonBeacon.qml fills it and acts on it.
// rows: [{type: "answer"|"header"|"item"|"try", title, subtitle, hint, icon,
//         iconSource, swatch}]; `selected` is an index into rows.
import QtQuick

FocusScope {
    id: view

    property color accent: "#0ea5e9"
    property color surface: "#141012"
    property color text: "#f0dede"
    property color muted: "#9c8b8d"
    property string font: "Inter"
    property string mono: "JetBrainsMono Nerd Font"
    property string iconFont: "Material Symbols Rounded"
    property real radius: 6

    property var rows: []
    property int selected: -1
    property alias query: input.text
    property bool busy: false
    property var chips: []          // the scope (and category) being browsed: ["Apps", "Games"]
    property string placeholder: "Search apps, files, settings…"

    signal edited(string text)
    signal back()                   // Backspace on an empty search: out of a chip
    signal tab()
    signal move(int delta)
    signal activate(int row, int modifiers)
    signal hoveredRow(int row)
    signal close()

    function focusInput() {
        input.forceActiveFocus();
    }

    implicitWidth: 680
    implicitHeight: panel.height

    Rectangle {
        id: panel
        width: view.width
        height: header.height + list.height + footer.height + 2
        radius: view.radius + 4
        color: view.surface
        border.color: Qt.rgba(view.accent.r, view.accent.g, view.accent.b, 0.6)
        border.width: 1
        clip: true

        // The search line.
        Item {
            id: header
            width: parent.width
            height: 64
            Text {
                id: lens
                anchors.left: parent.left
                anchors.leftMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                text: "search"
                font.family: view.iconFont
                font.pixelSize: 26
                color: view.accent
            }
            // The scope being browsed, as chips: Apps › Games ›
            Row {
                id: chipRow
                anchors.left: lens.right
                anchors.leftMargin: view.chips.length ? 12 : 0
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Repeater {
                    model: view.chips
                    Rectangle {
                        required property string modelData
                        required property int index
                        height: 28
                        width: chipText.implicitWidth + 22
                        radius: view.radius + 2
                        color: Qt.rgba(view.accent.r, view.accent.g, view.accent.b, index === view.chips.length - 1 ? 0.22 : 0.12)
                        border.width: 1
                        border.color: Qt.rgba(view.accent.r, view.accent.g, view.accent.b, 0.45)
                        Text {
                            id: chipText
                            anchors.centerIn: parent
                            text: parent.modelData + "  ›"
                            font.family: view.font
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: view.text
                        }
                    }
                }
            }
            TextInput {
                id: input
                anchors.left: chipRow.right
                anchors.leftMargin: 14
                anchors.right: parent.right
                anchors.rightMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                font.family: view.font
                font.pixelSize: 22
                color: view.text
                selectionColor: Qt.rgba(view.accent.r, view.accent.g, view.accent.b, 0.4)
                clip: true
                focus: true
                onTextEdited: view.edited(text)
                Keys.onPressed: event => {
                    const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                    if (event.key === Qt.Key_Backspace && input.text.length === 0 && view.chips.length) {
                        view.back(); event.accepted = true;
                    } else if (event.key === Qt.Key_Tab) {
                        view.tab(); event.accepted = true;
                    } else if (event.key === Qt.Key_Down || (ctrl && (event.key === Qt.Key_J || event.key === Qt.Key_N))) {
                        view.move(1); event.accepted = true;
                    } else if (event.key === Qt.Key_Up || (ctrl && (event.key === Qt.Key_K || event.key === Qt.Key_P)) || event.key === Qt.Key_Backtab) {
                        view.move(-1); event.accepted = true;
                    } else if (event.key === Qt.Key_PageDown) {
                        view.move(5); event.accepted = true;
                    } else if (event.key === Qt.Key_PageUp) {
                        view.move(-5); event.accepted = true;
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        view.activate(view.selected, event.modifiers); event.accepted = true;
                    } else if (event.key === Qt.Key_Escape) {
                        view.close(); event.accepted = true;
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: input.text.length === 0
                    text: view.placeholder
                    font: input.font
                    color: Qt.rgba(view.muted.r, view.muted.g, view.muted.b, 0.7)
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: Qt.rgba(view.text.r, view.text.g, view.text.b, 0.08)
            }
            // Thinking (files still coming in).
            Rectangle {
                anchors.bottom: parent.bottom
                height: 1
                width: parent.width * 0.25
                color: view.accent
                visible: view.busy
                SequentialAnimation on x {
                    running: view.busy
                    loops: Animation.Infinite
                    NumberAnimation { from: 0; to: header.width * 0.75; duration: 700; easing.type: Easing.InOutQuad }
                    NumberAnimation { from: header.width * 0.75; to: 0; duration: 700; easing.type: Easing.InOutQuad }
                }
            }
        }

        ListView {
            id: list
            anchors.top: header.bottom
            width: parent.width
            height: Math.min(contentHeight + 12, 470)
            topMargin: 6
            bottomMargin: 6
            clip: true
            model: view.rows
            currentIndex: view.selected
            highlightFollowsCurrentItem: false
            boundsBehavior: Flickable.StopAtBounds
            onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool on: index === view.selected
                readonly property string kind: modelData.type
                width: list.width
                height: kind === "header" ? 30 : kind === "answer" ? 84 : kind === "try" ? 44 : 50

                // Group name.
                Text {
                    visible: row.kind === "header"
                    anchors.left: parent.left
                    anchors.leftMargin: 22
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 5
                    text: (row.modelData.title || "").toUpperCase()
                    font.family: view.font
                    font.pixelSize: 11
                    font.letterSpacing: 1.2
                    font.weight: Font.DemiBold
                    color: view.muted
                }

                // A selectable row.
                Rectangle {
                    visible: row.kind !== "header"
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    radius: view.radius
                    color: row.on ? Qt.rgba(view.accent.r, view.accent.g, view.accent.b, 0.18)
                         : mouse.containsMouse ? Qt.rgba(view.text.r, view.text.g, view.text.b, 0.05) : "transparent"
                    Rectangle {
                        visible: row.on
                        width: 3
                        height: parent.height - 16
                        anchors.verticalCenter: parent.verticalCenter
                        radius: 1.5
                        color: view.accent
                    }

                    // Icon: an app's picture, a colour swatch, or a glyph.
                    Item {
                        id: icon
                        width: row.kind === "answer" ? 40 : 30
                        height: width
                        anchors.left: parent.left
                        anchors.leftMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        Image {
                            anchors.fill: parent
                            visible: !!row.modelData.iconSource && !row.modelData.swatch
                            source: row.modelData.iconSource || ""
                            sourceSize.width: 64
                            sourceSize.height: 64
                            asynchronous: true
                            smooth: true
                        }
                        Rectangle {
                            anchors.fill: parent
                            visible: !!row.modelData.swatch
                            radius: view.radius
                            color: row.modelData.swatch || "transparent"
                            border.color: Qt.rgba(view.text.r, view.text.g, view.text.b, 0.2)
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: !row.modelData.iconSource && !row.modelData.swatch
                            text: row.modelData.icon || "circle"
                            font.family: view.iconFont
                            font.pixelSize: row.kind === "answer" ? 30 : 22
                            color: row.on || row.kind === "answer" ? view.accent : view.text
                        }
                    }

                    Column {
                        anchors.left: icon.right
                        anchors.leftMargin: 14
                        anchors.right: hintText.left
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            width: parent.width
                            text: row.modelData.title || ""
                            font.family: row.kind === "answer" ? view.mono : view.font
                            font.pixelSize: row.kind === "answer" ? 28 : row.kind === "try" ? 13 : 15
                            font.weight: row.kind === "answer" ? Font.DemiBold : Font.Normal
                            color: row.kind === "try" ? view.muted : view.text
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            visible: !!row.modelData.subtitle
                            text: row.modelData.subtitle || ""
                            font.family: view.font
                            font.pixelSize: 12
                            color: view.muted
                            elide: Text.ElideMiddle
                        }
                    }

                    Text {
                        id: hintText
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.on ? (row.modelData.hint || "↵") : (row.modelData.tag || "")
                        font.family: view.mono
                        font.pixelSize: 11
                        color: row.on ? view.accent : Qt.rgba(view.muted.r, view.muted.g, view.muted.b, 0.8)
                    }

                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: view.hoveredRow(row.index)
                        onClicked: event => view.activate(row.index, event.modifiers)
                    }
                }
            }
        }

        // The keys.
        Item {
            id: footer
            anchors.top: list.bottom
            width: parent.width
            height: 34
            Rectangle {
                width: parent.width
                height: 1
                color: Qt.rgba(view.text.r, view.text.g, view.text.b, 0.08)
            }
            Text {
                anchors.centerIn: parent
                text: view.chips.length ? "↑↓ choose   ·   ↵ open   ·   ⌫ back   ·   esc back"
                                        : "↑↓ choose   ·   ↵ open   ·   ⇥ browse   ·   esc close"
                font.family: view.mono
                font.pixelSize: 11
                color: view.muted
            }
        }
    }
}
