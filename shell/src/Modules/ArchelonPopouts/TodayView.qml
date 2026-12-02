// Today: what the bar's clock, weather and media open. Plain QtQuick: everything comes in
// as properties and goes out as signals (the preview in tests/popouts-preview draws it
// with made-up values); ArchelonToday.qml fills it from the services.
//
// The date; a month calendar (today filled, the chosen day outlined, dots on days with
// events) and that day's events; the weather now, the next hours and days; what's playing;
// links to Settings.
import QtQuick
import "../ArchelonControlCenter"
import "popouts.js" as P

FocusScope {
    id: view

    property var ui: ({})
    property date now: new Date()
    property date month: new Date(now.getFullYear(), now.getMonth(), 1)   // the month shown
    property date selected: now
    property int weekStart: 1                 // 0 Sunday … 6
    property bool weekNumbers: false
    property bool calendarAvailable: false
    property var eventDays: ({})              // { "2026-11-30": true }
    property var events: []                   // the selected day's: [{ time, title, place, color }]
    // { state: "ok" | "loading" | "off", icon, temp, condition, place, high, low, feels,
    //   hours: [{ time, icon, temp }], days: [{ day, icon, high, low, rain }] }
    property var weather: null
    property var media: null                  // MediaStrip.media, or null
    readonly property int pad: 14

    signal monthShift(int delta)
    signal goToday()
    signal daySelected(date day)
    signal mediaCommand(string what)
    signal settingsPage(string where)
    signal closeRequested()

    width: 660
    implicitHeight: body.implicitHeight + pad * 2 + 2
    focus: true

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape)
            view.closeRequested();
        else if (event.key === Qt.Key_PageUp || (event.key === Qt.Key_Left && event.modifiers & Qt.ControlModifier))
            view.monthShift(-1);
        else if (event.key === Qt.Key_PageDown || (event.key === Qt.Key_Right && event.modifiers & Qt.ControlModifier))
            view.monthShift(1);
        else if (event.key === Qt.Key_Home)
            view.goToday();
        else
            return;
        event.accepted = true;
    }

    Panel { ui: view.ui }

    Column {
        id: body
        x: view.pad
        y: view.pad
        width: view.width - view.pad * 2
        spacing: 14

        // The date, and Settings.
        Item {
            width: parent.width
            height: 40
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0
                Text {
                    text: Qt.formatDate(view.now, "dddd")
                    font.family: view.ui.font
                    font.pixelSize: 12
                    color: view.ui.muted
                }
                Text {
                    text: Qt.formatDate(view.now, "d MMMM yyyy")
                    font.family: view.ui.font
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    color: view.ui.text
                }
            }
            IconButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                ui: view.ui
                icon: "settings"
                tip: "Settings"
                onClicked: view.settingsPage("")
            }
        }

        Row {
            width: parent.width
            spacing: 18

            // ---- The calendar and the day's events ----
            Column {
                id: calCol
                width: 296
                spacing: 10

                Item {
                    width: parent.width
                    height: 30
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Qt.formatDate(view.month, "MMMM yyyy")
                        font.family: view.ui.font
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: view.ui.text
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        TextButton {
                            ui: view.ui
                            anchors.verticalCenter: parent.verticalCenter
                            visible: view.month.getMonth() !== view.now.getMonth() || view.month.getFullYear() !== view.now.getFullYear()
                            text: "Today"
                            onClicked: view.goToday()
                        }
                        IconButton { ui: view.ui; size: 28; icon: "chevron_left"; tip: "Previous month"; onClicked: view.monthShift(-1) }
                        IconButton { ui: view.ui; size: 28; icon: "chevron_right"; tip: "Next month"; onClicked: view.monthShift(1) }
                    }
                }

                Grid {
                    id: cal
                    readonly property int cols: view.weekNumbers ? 8 : 7
                    readonly property real cell: calCol.width / cols
                    readonly property var cells: P.monthGrid(view.month.getFullYear(), view.month.getMonth(), view.weekStart)
                    readonly property var heads: {
                        const names = [];
                        for (let i = 0; i < 7; i++)
                            names.push(Qt.locale().dayName((view.weekStart + i) % 7, Locale.ShortFormat).slice(0, 2));
                        return names;
                    }
                    columns: cols
                    width: calCol.width

                    Repeater {
                        model: (view.weekNumbers ? ["Wk"] : []).concat(cal.heads)
                        Text {
                            required property string modelData
                            width: cal.cell
                            height: 22
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            font.family: view.ui.font
                            font.pixelSize: 11
                            color: view.ui.muted
                        }
                    }
                    Repeater {
                        model: 6 * cal.cols
                        Item {
                            id: cellItem
                            required property int index
                            readonly property int col: index % cal.cols
                            readonly property bool isWeek: view.weekNumbers && col === 0
                            readonly property var c: cal.cells[Math.floor(index / cal.cols) * 7 + (view.weekNumbers ? col - 1 : col)] || null
                            readonly property bool today: !isWeek && !!c && P.sameDay(c.date, view.now)
                            readonly property bool chosen: !isWeek && !!c && P.sameDay(c.date, view.selected) && !today
                            width: cal.cell
                            height: 34

                            Text {
                                visible: cellItem.isWeek
                                anchors.centerIn: parent
                                text: cellItem.isWeek && cal.cells[Math.floor(cellItem.index / cal.cols) * 7] ? P.weekNumber(cal.cells[Math.floor(cellItem.index / cal.cols) * 7 + 3].date) : ""
                                font.family: view.ui.mono
                                font.pixelSize: 11
                                color: view.ui.muted
                                opacity: 0.7
                            }
                            Rectangle {
                                visible: !cellItem.isWeek
                                anchors.centerIn: parent
                                width: Math.min(cal.cell - 4, 34)
                                height: 30
                                radius: view.ui.radius
                                color: cellItem.today ? view.ui.accent
                                     : dayMouse.containsMouse ? Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.08) : "transparent"
                                border.width: cellItem.chosen ? 1 : 0
                                border.color: view.ui.accent
                                Text {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: -1
                                    text: cellItem.c ? cellItem.c.day : ""
                                    font.family: view.ui.mono
                                    font.pixelSize: 13
                                    font.weight: cellItem.today ? Font.DemiBold : Font.Normal
                                    color: cellItem.today ? view.ui.onAccent : view.ui.text
                                    opacity: cellItem.c && cellItem.c.inMonth ? 1 : 0.35
                                }
                                Rectangle {
                                    visible: !!cellItem.c && !!view.eventDays[cellItem.c.key]
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 3
                                    width: 4
                                    height: 4
                                    radius: 2
                                    color: cellItem.today ? view.ui.onAccent : view.ui.accent
                                }
                                MouseArea {
                                    id: dayMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: if (cellItem.c) view.daySelected(cellItem.c.date)
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.08)
                }

                // The chosen day's events.
                Text {
                    text: P.sameDay(view.selected, view.now) ? "Today" : Qt.formatDate(view.selected, "dddd d MMMM")
                    font.family: view.ui.font
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: view.ui.muted
                }
                Text {
                    visible: view.events.length === 0
                    width: parent.width
                    text: view.calendarAvailable ? "Nothing on" : "No calendar connected. khal or the built-in calendar show events here."
                    wrapMode: Text.WordWrap
                    font.family: view.ui.font
                    font.pixelSize: 13
                    color: view.ui.muted
                }
                Column {
                    width: parent.width
                    spacing: 6
                    visible: view.events.length > 0
                    Repeater {
                        model: view.events.slice(0, 6)
                        Item {
                            required property var modelData
                            width: parent.width
                            height: Math.max(evTitle.implicitHeight + (modelData.place ? evPlace.implicitHeight : 0), 18)
                            Rectangle {
                                width: 3
                                height: parent.height
                                radius: 1
                                color: modelData.color || view.ui.accent
                            }
                            Text {
                                id: evTime
                                x: 10
                                width: 64
                                text: modelData.time || ""
                                font.family: view.ui.mono
                                font.pixelSize: 12
                                color: view.ui.muted
                            }
                            Text {
                                id: evTitle
                                anchors.left: evTime.right
                                anchors.right: parent.right
                                text: modelData.title || ""
                                font.family: view.ui.font
                                font.pixelSize: 13
                                color: view.ui.text
                                elide: Text.ElideRight
                            }
                            Text {
                                id: evPlace
                                anchors.left: evTitle.left
                                anchors.right: parent.right
                                anchors.top: evTitle.bottom
                                visible: !!modelData.place
                                text: modelData.place || ""
                                font.family: view.ui.font
                                font.pixelSize: 11
                                color: view.ui.muted
                                elide: Text.ElideRight
                            }
                        }
                    }
                    Text {
                        visible: view.events.length > 6
                        text: "and " + (view.events.length - 6) + " more"
                        font.family: view.ui.font
                        font.pixelSize: 12
                        color: view.ui.muted
                    }
                }
            }

            Rectangle {
                width: 1
                height: Math.max(calCol.height, weatherCol.height)
                color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.08)
            }

            // ---- Weather, media ----
            Column {
                id: weatherCol
                width: body.width - calCol.width - 1 - 18 * 2
                spacing: 12

                readonly property var w: view.weather || ({ state: "off" })

                // Without weather: why, and where to turn it on.
                Item {
                    visible: weatherCol.w.state !== "ok"
                    width: parent.width
                    height: 64
                    Text {
                        id: offIcon
                        anchors.verticalCenter: parent.verticalCenter
                        text: weatherCol.w.state === "loading" ? "cloud_sync" : "cloud_off"
                        font.family: view.ui.iconFont
                        font.pixelSize: 28
                        color: view.ui.muted
                    }
                    Column {
                        anchors.left: offIcon.right
                        anchors.leftMargin: 12
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Text {
                            text: weatherCol.w.state === "loading" ? "Getting the weather…" : "Weather is off"
                            font.family: view.ui.font
                            font.pixelSize: 13
                            color: view.ui.text
                        }
                        TextButton {
                            visible: weatherCol.w.state !== "loading"
                            ui: view.ui
                            text: "Turn on in Settings"
                            onClicked: view.settingsPage("system")
                        }
                    }
                }

                // Now.
                Item {
                    visible: weatherCol.w.state === "ok"
                    width: parent.width
                    height: 56
                    Text {
                        id: nowIcon
                        anchors.verticalCenter: parent.verticalCenter
                        text: weatherCol.w.icon || "cloud"
                        font.family: view.ui.iconFont
                        font.pixelSize: 40
                        color: view.ui.accent
                    }
                    Text {
                        id: nowTemp
                        anchors.left: nowIcon.right
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: weatherCol.w.temp || ""
                        font.family: view.ui.mono
                        font.pixelSize: 30
                        color: view.ui.text
                    }
                    Column {
                        anchors.left: nowTemp.right
                        anchors.leftMargin: 12
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        Text {
                            width: parent.width
                            text: weatherCol.w.condition || ""
                            font.family: view.ui.font
                            font.pixelSize: 13
                            color: view.ui.text
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            text: [weatherCol.w.place, weatherCol.w.high && weatherCol.w.low ? weatherCol.w.high + " / " + weatherCol.w.low : ""].filter(s => s).join(" · ")
                            font.family: view.ui.font
                            font.pixelSize: 12
                            color: view.ui.muted
                            elide: Text.ElideRight
                        }
                    }
                }

                // The next hours.
                Row {
                    visible: weatherCol.w.state === "ok" && (weatherCol.w.hours || []).length > 0
                    width: parent.width
                    Repeater {
                        model: (weatherCol.w.hours || []).slice(0, 6)
                        Column {
                            required property var modelData
                            width: weatherCol.width / 6
                            spacing: 3
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.time
                                font.family: view.ui.mono
                                font.pixelSize: 11
                                color: view.ui.muted
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.icon
                                font.family: view.ui.iconFont
                                font.pixelSize: 20
                                color: view.ui.text
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.temp
                                font.family: view.ui.mono
                                font.pixelSize: 12
                                color: view.ui.text
                            }
                        }
                    }
                }

                // The next days.
                Column {
                    visible: weatherCol.w.state === "ok" && (weatherCol.w.days || []).length > 0
                    width: parent.width
                    spacing: 0
                    Repeater {
                        model: (weatherCol.w.days || []).slice(0, 5)
                        Item {
                            required property var modelData
                            width: parent.width
                            height: 26
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 92
                                text: modelData.day
                                font.family: view.ui.font
                                font.pixelSize: 13
                                color: view.ui.text
                                elide: Text.ElideRight
                            }
                            Text {
                                x: 96
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.icon
                                font.family: view.ui.iconFont
                                font.pixelSize: 18
                                color: view.ui.muted
                            }
                            Text {
                                x: 124
                                anchors.verticalCenter: parent.verticalCenter
                                visible: modelData.rain > 0
                                text: modelData.rain + " %"
                                font.family: view.ui.mono
                                font.pixelSize: 11
                                color: view.ui.muted
                            }
                            Text {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.low + "  " + modelData.high
                                font.family: view.ui.mono
                                font.pixelSize: 12
                                color: view.ui.text
                            }
                        }
                    }
                }

                Rectangle {
                    visible: !!view.media
                    width: parent.width
                    height: 1
                    color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.08)
                }

                MediaStrip {
                    width: parent.width
                    visible: !!view.media
                    ui: view.ui
                    media: view.media || ({})
                    onCommand: what => view.mediaCommand(what)
                }
            }
        }

        // Links.
        Flow {
            width: parent.width
            spacing: 6
            TextButton { ui: view.ui; icon: "schedule"; text: "Date & time"; onClicked: view.settingsPage("system") }
            TextButton { ui: view.ui; icon: "partly_cloudy_day"; text: "Weather"; onClicked: view.settingsPage("system") }
            TextButton { ui: view.ui; icon: "wallpaper"; text: "Wallpaper"; onClicked: view.settingsPage("appearance") }
        }
    }
}
