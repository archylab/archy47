// Archelon desktop widget: the clock. Archelon's own, not upstream's DClockWidget:
// a big, light time in the display font, the day and date in the caption, and the day
// so far as a hairline with a dot at the current time. Card style via ArchelonCard.
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.DCommon.Widgets

Item {
    id: root

    property real widgetWidth: 340
    property real widgetHeight: 190
    property real defaultWidth: 340
    property real defaultHeight: 190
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

    ArchelonCard {
        title: Qt.locale().standaloneDayName(root.now.getDay())
        detail: root.now.getDate() + " " + Qt.locale().standaloneMonthName(root.now.getMonth())
        transparency: root.cfg.transparency ?? 0.72

        Item {
            id: face
            anchors.fill: parent

            Row {
                id: timeRow
                anchors.left: parent.left
                anchors.leftMargin: -big.font.pixelSize * 0.04   // optical alignment with the caption
                // Centred in the space above the day line.
                y: Math.max(0, (face.height - dayLine.height - height) / 2)
                spacing: 10

                StyledText {
                    id: big
                    text: root.hh + ":" + root.mm
                    fontToken: "display"
                    font.weight: Font.Light
                    // As big as fits: the height above the day line, or the width
                    // (about 0.6 em per glyph, plus room for the seconds column).
                    readonly property real size: Math.max(24, Math.min((face.height - dayLine.height - 12) * 0.95,
                                                                       face.width / ((root.hh.length + 3) * 0.58 + 1.4)))
                    font.pixelSize: size
                    font.letterSpacing: -size * 0.03
                    font.features: { "tnum": 1 }
                    color: Theme.surfaceText
                    wrapMode: Text.NoWrap
                }

                Column {
                    anchors.bottom: big.bottom
                    anchors.bottomMargin: big.font.pixelSize * 0.17
                    spacing: 0

                    StyledText {
                        visible: !root.use24h && SettingsData.showAmPm
                        text: root.hour < 12 ? "AM" : "PM"
                        color: Theme.primary
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.8
                    }
                    StyledText {
                        visible: root.showSeconds
                        text: root.ss
                        fontToken: "display"
                        font.weight: Font.Light
                        font.features: { "tnum": 1 }
                        color: Theme.withAlpha(Theme.surfaceText, 0.45)
                        font.pixelSize: Math.max(Theme.fontSizeMedium, big.font.pixelSize * 0.3)
                    }
                }
            }

            // The day so far, as a hairline with a glowing dot at "now".
            Item {
                id: dayLine
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 8

                ArchelonMeter {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: 2
                    value: root.dayProgress
                    fillColor: Theme.withAlpha(Theme.primary, 0.7)
                }
                Rectangle {
                    x: Math.max(0, Math.min(parent.width - width, parent.width * root.dayProgress - width / 2))
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8
                    height: 8
                    radius: 4
                    color: Theme.primary
                    border.width: 2
                    border.color: Theme.withAlpha(Theme.primary, 0.35)
                }
            }
        }
    }
}
