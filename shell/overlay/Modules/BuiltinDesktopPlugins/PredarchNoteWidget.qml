// Predarch desktop widget: a sticky note. Click and type; it saves itself.
import QtQuick
import qs.Common
import qs.DCommon.Widgets

Item {
    id: root

    property real widgetWidth: 260
    property real widgetHeight: 220
    property real defaultWidth: 260
    property real defaultHeight: 220
    property real minWidth: 160
    property real minHeight: 120
    property string instanceId: ""
    property var instanceData: null
    readonly property var cfg: instanceData?.config ?? ({})
    enabled: instanceData?.enabled ?? true

    // Save a moment after typing stops, into this widget's own settings.
    Timer {
        id: save
        interval: 800
        onTriggered: {
            if (root.instanceId !== "" && edit.text !== (root.cfg.text ?? ""))
                SettingsData.updateDesktopWidgetInstanceConfig(root.instanceId, {"text": edit.text});
        }
    }

    PixelPanel {
        title: "Note"
        icon: "sticky_note_2"
        transparency: root.cfg.transparency ?? 0.85

        Flickable {
            anchors.fill: parent
            contentHeight: edit.implicitHeight
            clip: true
            TextEdit {
                id: edit
                width: parent.width
                text: root.cfg.text ?? ""
                wrapMode: TextEdit.Wrap
                color: Theme.surfaceText
                selectionColor: Theme.primary
                selectedTextColor: Theme.onPrimary
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.fontSizeMedium
                onTextChanged: save.restart()

                StyledText {
                    visible: edit.text === "" && !edit.activeFocus
                    text: "Click to write a note…"
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeMedium
                }
            }
        }
    }
}
