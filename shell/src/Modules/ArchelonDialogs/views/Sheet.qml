// A dialog's frame: an icon and title, a line under it, what goes inside (the default
// property), and buttons on the right. Plain QtQuick: colours and fonts come in `ui`.
//   buttons: [{ label, key, primary?, danger?, enabled? }] -> pressed(key)
// Esc asks to close (`pressed("close")`), Enter presses the primary button.
import QtQuick
import "../../ArchelonSettings/Custom/parts"

FocusScope {
    id: sheet
    property var ui: null
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property var buttons: []
    property int pad: 20
    default property alias body: bodyCol.data
    property alias bodySpacing: bodyCol.spacing
    signal pressed(string key)

    width: parent ? parent.width : 440
    implicitHeight: col.implicitHeight + pad * 2
    height: implicitHeight

    function primaryKey() {
        const b = buttons.find(x => x.primary && x.enabled !== false);
        return b ? b.key : "";
    }
    Keys.onEscapePressed: event => { sheet.pressed("close"); event.accepted = true; }
    Keys.onReturnPressed: event => { const k = primaryKey(); if (k) sheet.pressed(k); event.accepted = true; }
    Keys.onEnterPressed: event => { const k = primaryKey(); if (k) sheet.pressed(k); event.accepted = true; }

    Column {
        id: col
        x: sheet.pad
        y: sheet.pad
        width: sheet.width - sheet.pad * 2
        spacing: 16

        Row {
            width: parent.width
            spacing: 12
            visible: sheet.title !== ""
            Text {
                id: glyph
                visible: sheet.icon !== ""
                text: sheet.icon
                font.family: sheet.ui.iconFont
                font.pixelSize: 24
                color: sheet.ui.accent
                anchors.verticalCenter: heading.verticalCenter
            }
            Column {
                id: heading
                width: parent.width - (glyph.visible ? glyph.width + 12 : 0)
                spacing: 3
                Label {
                    ui: sheet.ui
                    text: sheet.title
                    size: 16
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                }
                Label {
                    ui: sheet.ui
                    visible: sheet.subtitle !== ""
                    text: sheet.subtitle
                    muted: true
                    size: 12
                }
            }
        }

        Column {
            id: bodyCol
            width: parent.width
            spacing: 10
            visible: children.length > 0
        }

        Item {
            width: parent.width
            height: 30
            visible: sheet.buttons.length > 0
            Row {
                anchors.right: parent.right
                spacing: 8
                Repeater {
                    model: sheet.buttons
                    Pill {
                        required property var modelData
                        ui: sheet.ui
                        label: modelData.label
                        primary: !!modelData.primary
                        danger: !!modelData.danger
                        enabled: modelData.enabled !== false
                        onClicked: sheet.pressed(modelData.key)
                    }
                }
            }
        }
    }
}
