// Predarch desktop widget: this month, today filled in.
import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Widgets

Item {
    id: root

    property real widgetWidth: 300
    property real widgetHeight: 260
    property real defaultWidth: 300
    property real defaultHeight: 260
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

    PixelPanel {
        title: Qt.locale().standaloneMonthName(root.month) + " " + root.year
        icon: "calendar_month"
        transparency: root.cfg.transparency ?? 0.8

        Grid {
            id: grid
            anchors.fill: parent
            columns: 7
            readonly property real cell: Math.min(width / 7, height / 7)
            spacing: 0

            Repeater {
                model: ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]
                delegate: StyledText {
                    required property string modelData
                    width: grid.cell
                    height: grid.cell
                    text: modelData
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
            Repeater {
                model: root.lead + root.days
                delegate: Rectangle {
                    required property int index
                    readonly property int day: index - root.lead + 1
                    readonly property bool isToday: day === root.today.getDate()
                    width: grid.cell
                    height: grid.cell
                    radius: width / 2
                    color: isToday ? Theme.primary : "transparent"
                    StyledText {
                        anchors.centerIn: parent
                        visible: parent.day > 0
                        text: parent.day
                        color: parent.isToday ? Theme.onPrimary : Theme.surfaceText
                        font.pixelSize: Theme.fontSizeMedium
                    }
                }
            }
        }
    }
}
