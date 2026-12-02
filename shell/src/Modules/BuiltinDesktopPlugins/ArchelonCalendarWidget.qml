// Archelon desktop widget: this month, today in a soft accent circle, weekends quieter.
import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Widgets

Item {
    id: root

    property real widgetWidth: 300
    property real widgetHeight: 280
    property real defaultWidth: 300
    property real defaultHeight: 280
    property real minWidth: 220
    property real minHeight: 200
    property string instanceId: ""
    property var instanceData: null
    readonly property var cfg: instanceData?.config ?? ({})
    enabled: instanceData?.enabled ?? true

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    readonly property date today: clock.date
    readonly property int year: today.getFullYear()
    readonly property int month: today.getMonth()
    // Monday-first grid: blanks before the 1st, then the days.
    readonly property int lead: (new Date(year, month, 1).getDay() + 6) % 7
    readonly property int days: new Date(year, month + 1, 0).getDate()

    ArchelonCard {
        title: Qt.locale().standaloneMonthName(root.month)
        detail: root.year
        transparency: root.cfg.transparency ?? 0.72

        Grid {
            id: grid
            anchors.fill: parent
            columns: 7
            readonly property real cellW: width / 7
            readonly property real cellH: height / 7
            spacing: 0

            Repeater {
                model: ["M", "T", "W", "T", "F", "S", "S"]
                delegate: StyledText {
                    required property string modelData
                    required property int index
                    width: grid.cellW
                    height: grid.cellH
                    text: modelData
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: Theme.withAlpha(Theme.surfaceText, index >= 5 ? 0.3 : 0.45)
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                }
            }
            Repeater {
                model: root.lead + root.days
                delegate: Item {
                    required property int index
                    readonly property int day: index - root.lead + 1
                    readonly property bool isToday: day === root.today.getDate()
                    readonly property bool weekend: index % 7 >= 5
                    width: grid.cellW
                    height: grid.cellH
                    Rectangle {
                        anchors.centerIn: parent
                        visible: parent.isToday
                        width: Math.min(parent.width, parent.height) * 0.86
                        height: width
                        radius: width / 2
                        color: Theme.primary
                    }
                    StyledText {
                        anchors.centerIn: parent
                        visible: parent.day > 0
                        text: parent.day
                        font.features: { "tnum": 1 }
                        color: parent.isToday ? Theme.onPrimary
                             : Theme.withAlpha(Theme.surfaceText, parent.weekend ? 0.5 : 0.85)
                        font.pixelSize: Theme.fontSizeMedium - 1
                        font.weight: parent.isToday ? Font.DemiBold : Font.Normal
                    }
                }
            }
        }
    }
}
