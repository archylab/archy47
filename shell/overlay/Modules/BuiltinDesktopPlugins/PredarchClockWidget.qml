// Predarch desktop widget: the clock. Predarch's own, not upstream's DClockWidget:
// a big time in the display font, the date in the header, and the day as a row of
// 24 hour cells (same cells as the battery widget). Card style via PixelPanel.
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.DCommon.Widgets

Item {
    id: root

    property real widgetWidth: 300
    property real widgetHeight: 170
    property real defaultWidth: 300
    property real defaultHeight: 170
    property real minWidth: 220
    property real minHeight: 140
    property string instanceId: ""
    property var instanceData: null
    readonly property var cfg: instanceData?.config ?? ({})
    enabled: instanceData?.enabled ?? true

    readonly property bool showSeconds: cfg.showSeconds ?? true
    readonly property bool use24h: SettingsData.use24HourClock
    readonly property date now: clock.date
    readonly property int hour: now.getHours()
    readonly property int minute: now.getMinutes()
    readonly property real dayProgress: (hour * 60 + minute) / 1440

    readonly property string hh: {
        const h = use24h ? hour : (hour % 12 || 12);
        return use24h || SettingsData.padHours12Hour ? String(h).padStart(2, "0") : String(h);
    }
    readonly property string mm: String(minute).padStart(2, "0")
    readonly property string ss: String(now.getSeconds()).padStart(2, "0")

    SystemClock {
        id: clock
        precision: root.showSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    // The clock can stall across suspend; poke it awake on resume.
    Connections {
        target: SessionService
        function onSessionResumed() {
            clock.enabled = false;
            clock.enabled = true;
        }
    }

    PixelPanel {
        title: Qt.locale().standaloneDayName(root.now.getDay()) + " · " + root.now.getDate() + " "
               + Qt.locale().standaloneMonthName(root.now.getMonth())
        icon: "schedule"
        transparency: root.cfg.transparency ?? 0.8

        Item {
            id: face
            anchors.fill: parent

            Row {
                id: timeRow
                anchors.left: parent.left
                // Centred in the space above the hour cells.
                y: Math.max(0, (face.height - cells.height - height) / 2)
                spacing: 8

                StyledText {
                    id: big
                    text: root.hh + ":" + root.mm
                    font.family: Theme.displayFontFamily
                    // As big as fits: the height above the hour cells, or the width
                    // (about 0.6 em per glyph, plus room for the seconds column).
                    font.pixelSize: Math.max(24, Math.min((face.height - cells.height - 8) * 0.9,
                                                          face.width / (text.length * 0.6 + 1.3)))
                    color: Theme.surfaceText
                }

                Column {
                    anchors.bottom: big.bottom
                    anchors.bottomMargin: big.font.pixelSize * 0.14
                    spacing: 2

                    StyledText {
                        visible: !root.use24h && SettingsData.showAmPm
                        text: root.hour < 12 ? "AM" : "PM"
                        color: Theme.primary
                        font.pixelSize: Theme.fontSizeSmall
                        font.letterSpacing: 1
                    }
                    StyledText {
                        visible: root.showSeconds
                        text: root.ss
                        color: Theme.surfaceVariantText
                        font.family: Theme.displayFontFamily
                        font.pixelSize: Math.max(Theme.fontSizeMedium, big.font.pixelSize * 0.32)
                    }
                }
            }

            // The day so far: one cell per hour, the current hour half lit.
            Row {
                id: cells
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 10
                spacing: 3

                Repeater {
                    model: 24
                    delegate: Rectangle {
                        required property int index
                        width: (cells.width - cells.spacing * 23) / 24
                        height: cells.height
                        radius: 3
                        color: index < root.hour ? Theme.primary
                             : index === root.hour ? Theme.withAlpha(Theme.primary, 0.55)
                             : Theme.withAlpha(Theme.primary, 0.15)
                    }
                }
            }
        }
    }
}
