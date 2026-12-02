// Privacy & Security › Screen time (when tracking is on): this week as bars, a daily limit,
// the apps you used most (click one to give it its own limit), and clearing the history.
// Everything stays on this computer. WellbeingService (available, revision, summary,
// appName, formatDuration, appLimitMinutes, setAppLimit, clearHistory),
// SettingsData.wellbeingDailyLimit / wellbeingAppLimits.
import QtQuick
import qs.Common
import qs.Services
import "parts"
import "../../../Common/Wellbeing.js" as W

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    property var days: []
    property string openApp: ""
    property bool clearArmed: false
    readonly property date today: new Date()
    readonly property int firstDay: SettingsData.firstDayOfWeek >= 7 || SettingsData.firstDayOfWeek < 0 ? Qt.locale().firstDayOfWeek : SettingsData.firstDayOfWeek
    readonly property var week: W.weekDays(days, today, firstDay, today)
    readonly property var weekSoFar: week.filter(d => !d.future)
    readonly property var topApps: W.topApps(weekSoFar, 6)
    readonly property var limits: SettingsData.wellbeingAppLimits || {}
    // The most used apps, then any other app with a limit.
    readonly property var apps: topApps.concat(Object.keys(limits).filter(id => Number(limits[id]) > 0 && !topApps.some(t => t.appId === id))
                                                                .map(id => ({ appId: id, seconds: 0 })))
    readonly property real peak: Math.max(3600, SettingsData.wellbeingDailyLimit * 60, ...week.map(d => d.active))

    function refresh() { if (WellbeingService.available) WellbeingService.summary(result => list.days = result); }
    Component.onCompleted: refresh()
    Connections {
        target: WellbeingService
        function onRevisionChanged() { list.refresh(); }
        function onAvailableChanged() { list.refresh(); }
    }
    function fmt(s) { return WellbeingService.formatDuration(s); }
    function fmtLimit(m) { return m > 0 ? fmt(m * 60) : "Off"; }

    Note {
        visible: !WellbeingService.available
        ui: list.ui
        text: "Screen time isn't available."
    }

    // This week.
    Item {
        visible: WellbeingService.available
        width: list.width
        height: 168
        Row {
            x: 18; y: 14
            spacing: 24
            Column {
                Text { text: "Today"; font.family: list.ui.font; font.pixelSize: 12; color: list.ui.muted }
                Text { text: list.fmt((list.week.find(d => d.today) || { active: 0 }).active); font.family: list.ui.font; font.pixelSize: 20; font.weight: Font.DemiBold; color: list.ui.text }
            }
            Column {
                Text { text: "This week"; font.family: list.ui.font; font.pixelSize: 12; color: list.ui.muted }
                Text { text: list.fmt(W.totalSeconds(list.weekSoFar)); font.family: list.ui.font; font.pixelSize: 20; font.weight: Font.DemiBold; color: list.ui.text }
            }
        }
        Item {
            id: chart
            x: 18
            y: 70
            width: list.width - 36
            height: 74
            Rectangle {   // the daily limit
                visible: SettingsData.wellbeingDailyLimit > 0
                width: parent.width
                height: 1
                y: parent.height - parent.height * SettingsData.wellbeingDailyLimit * 60 / list.peak
                color: Qt.rgba(list.ui.accent.r, list.ui.accent.g, list.ui.accent.b, 0.5)
            }
            Row {
                anchors.bottom: parent.bottom
                spacing: 8
                Repeater {
                    model: list.week
                    Item {
                        id: day
                        required property var modelData
                        width: (chart.width - 6 * 8) / 7
                        height: chart.height
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            radius: Math.min(4, list.ui.radius)
                            height: Math.max(3, parent.height * day.modelData.active / list.peak)
                            color: day.modelData.today ? list.ui.accent
                                 : Qt.rgba(list.ui.text.r, list.ui.text.g, list.ui.text.b, day.modelData.future ? 0.05 : 0.18)
                        }
                    }
                }
            }
        }
        Row {
            x: 18
            y: chart.y + chart.height + 4
            spacing: 8
            Repeater {
                model: list.week
                Text {
                    required property var modelData
                    width: (chart.width - 6 * 8) / 7
                    horizontalAlignment: Text.AlignHCenter
                    text: Qt.locale().dayName(modelData.weekday, Locale.ShortFormat)
                    font.family: list.ui.font
                    font.pixelSize: 11
                    color: modelData.today ? list.ui.accent : list.ui.muted
                }
            }
        }
    }
    Option {
        ui: list.ui
        label: "Daily limit"
        detail: SettingsData.wellbeingDailyLimit > 0 ? "A notification when today passes it" : "No limit"
        Stepper {
            ui: list.ui
            value: SettingsData.wellbeingDailyLimit
            min: 0; max: 720; step: 30
            format: v => list.fmtLimit(v)
            onChanged: v => SettingsData.set("wellbeingDailyLimit", v)
        }
    }

    // The apps.
    Repeater {
        model: WellbeingService.available ? list.apps : []
        Column {
            id: app
            required property var modelData
            readonly property int limit: WellbeingService.appLimitMinutes(modelData.appId)
            readonly property bool open: list.openApp === modelData.appId
            width: list.width
            Line {
                ui: list.ui
                icon: app.limit > 0 ? "timer" : "apps"
                title: WellbeingService.appName(app.modelData.appId)
                detail: [app.modelData.seconds > 0 ? list.fmt(app.modelData.seconds) + " this week" : "",
                         app.limit > 0 ? "limit " + list.fmt(app.limit * 60) + " a day" : ""].filter(x => x).join(" · ")
                active: app.open
                onClicked: list.openApp = app.open ? "" : app.modelData.appId
            }
            Option {
                visible: app.open
                ui: list.ui
                indent: 54
                label: "Limit for this app"
                Stepper {
                    ui: list.ui
                    value: app.limit
                    min: 0; max: 720; step: 15
                    format: v => list.fmtLimit(v)
                    onChanged: v => WellbeingService.setAppLimit(app.modelData.appId, v)
                }
            }
        }
    }
    Line {
        visible: WellbeingService.available
        ui: list.ui
        icon: "delete_sweep"
        title: list.clearArmed ? "Press again to clear" : "Clear screen time history"
        detail: "Kept for " + W.retentionDays + " days, only on this computer"
        active: list.clearArmed
        onClicked: {
            if (!list.clearArmed) { list.clearArmed = true; disarm.restart(); return; }
            list.clearArmed = false;
            WellbeingService.clearHistory();
            list.days = [];
        }
        Timer { id: disarm; interval: 4000; onTriggered: list.clearArmed = false }
    }
}
