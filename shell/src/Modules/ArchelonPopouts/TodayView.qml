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

        // The date, large, and Settings.
        Item {
            width: parent.width
            height: 54
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Text {
                    text: Qt.formatDate(view.now, "dddd").toUpperCase()
                    font.family: view.ui.font
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.6
                    color: view.ui.accent
                }
                Row {
                    spacing: 8
                    Text {
                        text: Qt.formatDate(view.now, "d MMMM")
                        font.family: view.ui.font
                        font.pixelSize: 26
                        font.weight: Font.DemiBold
                        font.letterSpacing: -0.4
                        color: view.ui.text
                    }
                    Text {
                        anchors.baseline: parent.children[0].baseline
                        text: Qt.formatDate(view.now, "yyyy")
                        font.family: view.ui.font
                        font.pixelSize: 26
                        font.weight: Font.Light
                        color: view.ui.muted
                        opacity: 0.6
                    }
                }
            }
            IconButton {
                anchors.right: parent.right
                anchors.top: parent.top
                ui: view.ui
                icon: "settings"
                tip: "Settings"
                onClicked: view.settingsPage("")
            }
        }

        Row {
            width: parent.width
            spacing: 20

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
                        textFormat: Text.StyledText
                        text: Qt.formatDate(view.month, "MMMM") + ` <font color="${view.ui.muted}">${Qt.formatDate(view.month, "yyyy")}</font>`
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
                            height: 24
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData.toUpperCase()
                            font.family: view.ui.font
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1
                            color: view.ui.muted
                            opacity: 0.7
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
                            height: 36

                            Text {
                                visible: cellItem.isWeek
                                anchors.centerIn: parent
                                text: cellItem.isWeek && cal.cells[Math.floor(cellItem.index / cal.cols) * 7] ? P.weekNumber(cal.cells[Math.floor(cellItem.index / cal.cols) * 7 + 3].date) : ""
                                font.family: view.ui.mono
                                font.pixelSize: 11
                                color: view.ui.muted
                                opacity: 0.7
                            }
                            readonly property bool weekend: !!c && (c.date.getDay() === 0 || c.date.getDay() === 6)
                            Rectangle {
                                visible: !cellItem.isWeek
                                anchors.centerIn: parent
                                width: 32
                                height: 32
                                radius: 16
                                color: cellItem.today ? view.ui.accent
                                     : dayMouse.containsMouse ? Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.09) : "transparent"
                                border.width: cellItem.chosen ? 1.5 : 0
                                border.color: view.ui.accent
                                Behavior on color { ColorAnimation { duration: 120 } }
                                Text {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: !!cellItem.c && !!view.eventDays[cellItem.c.key] ? -2 : 0
                                    text: cellItem.c ? cellItem.c.day : ""
                                    font.family: view.ui.font
                                    font.features: { "tnum": 1 }
                                    font.pixelSize: 13
                                    font.weight: cellItem.today ? Font.Bold : Font.Medium
                                    color: cellItem.today ? view.ui.onAccent : cellItem.weekend ? view.ui.muted : view.ui.text
                                    opacity: cellItem.c && cellItem.c.inMonth ? 1 : 0.22
                                }
                                Rectangle {
                                    visible: !!cellItem.c && !!view.eventDays[cellItem.c.key]
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 4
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
                    text: (P.sameDay(view.selected, view.now) ? "Today" : Qt.formatDate(view.selected, "dddd d MMMM")).toUpperCase()
                    font.family: view.ui.font
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.2
                    color: view.ui.muted
                }
                Row {
                    visible: view.events.length === 0
                    width: parent.width
                    spacing: 10
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: view.calendarAvailable ? "event_available" : "calendar_add_on"
                        font.family: view.ui.iconFont
                        font.pixelSize: 20
                        color: view.ui.muted
                        opacity: 0.7
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 30
                        text: view.calendarAvailable ? "Nothing on" : "No calendar connected yet"
                        wrapMode: Text.WordWrap
                        font.family: view.ui.font
                        font.pixelSize: 13
                        color: view.ui.muted
                    }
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
                                font.family: view.ui.font
                                font.features: { "tnum": 1 }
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

            // ---- Weather, media: on a card of their own ----
            Rectangle {
                id: weatherCard
                width: body.width - calCol.width - 20
                height: Math.max(calCol.height, weatherCol.implicitHeight + 32)
                radius: 12
                color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.045)
                border.width: 1
                border.color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.05)

            Column {
                id: weatherCol
                x: 16
                y: w.state === "ok" ? 16 : Math.round((weatherCard.height - implicitHeight) / 2)
                width: weatherCard.width - 32
                spacing: 14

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
                    height: 60
                    Text {
                        id: nowTemp
                        anchors.verticalCenter: parent.verticalCenter
                        text: weatherCol.w.temp || ""
                        font.family: view.ui.font
                        font.pixelSize: 46
                        font.weight: Font.Light
                        font.letterSpacing: -1.5
                        color: view.ui.text
                    }
                    Text {
                        id: nowIcon
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: weatherCol.w.icon || "cloud"
                        font.family: view.ui.iconFont
                        font.pixelSize: 38
                        color: view.ui.accent
                    }
                    Column {
                        anchors.left: nowTemp.right
                        anchors.leftMargin: 14
                        anchors.right: nowIcon.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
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

                // The next hours, on a strip.
                Rectangle {
                    visible: weatherCol.w.state === "ok" && (weatherCol.w.hours || []).length > 0
                    width: parent.width
                    height: hours.implicitHeight + 20
                    radius: 10
                    color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.04)
                    Row {
                        id: hours
                        y: 10
                        width: parent.width
                        Repeater {
                            model: (weatherCol.w.hours || []).slice(0, 6)
                            Column {
                                required property var modelData
                                required property int index
                                width: hours.width / 6
                                spacing: 5
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: parent.index === 0 ? "Now" : modelData.time.replace(/:00$/, "")
                                    font.family: view.ui.font
                                    font.features: { "tnum": 1 }
                                    font.pixelSize: 11
                                    font.weight: parent.index === 0 ? Font.DemiBold : Font.Normal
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
                                    font.family: view.ui.font
                                    font.features: { "tnum": 1 }
                                    font.pixelSize: 13
                                    font.weight: Font.Medium
                                    color: view.ui.text
                                }
                            }
                        }
                    }
                }

                // The next days: each one's low to high on a bar spanning the week's range.
                Column {
                    id: days
                    visible: weatherCol.w.state === "ok" && (weatherCol.w.days || []).length > 0
                    width: parent.width
                    spacing: 2
                    readonly property var list: (weatherCol.w.days || []).slice(0, 5)
                    readonly property real lo: Math.min(...list.map(d => parseFloat(d.low)).filter(n => !isNaN(n)), 99)
                    readonly property real hi: Math.max(...list.map(d => parseFloat(d.high)).filter(n => !isNaN(n)), -99)
                    Repeater {
                        model: days.list
                        Item {
                            id: dayRow
                            required property var modelData
                            readonly property real low: parseFloat(modelData.low)
                            readonly property real high: parseFloat(modelData.high)
                            width: parent.width
                            height: 30
                            Text {
                                id: dayName
                                anchors.verticalCenter: parent.verticalCenter
                                width: 84
                                text: modelData.day
                                font.family: view.ui.font
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: view.ui.text
                                elide: Text.ElideRight
                            }
                            Column {
                                id: dayIcon
                                anchors.left: dayName.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: 34
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: dayRow.modelData.icon
                                    font.family: view.ui.iconFont
                                    font.pixelSize: 18
                                    color: view.ui.text
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    visible: dayRow.modelData.rain >= 10
                                    text: dayRow.modelData.rain + "%"
                                    font.family: view.ui.font
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                    color: view.ui.accent
                                }
                            }
                            Text {
                                id: lowText
                                anchors.left: dayIcon.right
                                anchors.leftMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                width: 32
                                horizontalAlignment: Text.AlignRight
                                text: dayRow.modelData.low
                                font.family: view.ui.font
                                font.features: { "tnum": 1 }
                                font.pixelSize: 13
                                color: view.ui.muted
                            }
                            Text {
                                id: highText
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: 32
                                horizontalAlignment: Text.AlignRight
                                text: dayRow.modelData.high
                                font.family: view.ui.font
                                font.features: { "tnum": 1 }
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: view.ui.text
                            }
                            // The bar: the week's range as a track, this day's part filled.
                            Rectangle {
                                id: track
                                anchors.left: lowText.right
                                anchors.leftMargin: 10
                                anchors.right: highText.left
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                height: 5
                                radius: 2.5
                                color: Qt.rgba(view.ui.text.r, view.ui.text.g, view.ui.text.b, 0.08)
                                readonly property real span: Math.max(1, days.hi - days.lo)
                                Rectangle {
                                    visible: !isNaN(dayRow.low) && !isNaN(dayRow.high)
                                    x: track.width * (dayRow.low - days.lo) / track.span
                                    width: Math.max(height, track.width * (dayRow.high - dayRow.low) / track.span)
                                    height: parent.height
                                    radius: parent.radius
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0; color: Qt.rgba(view.ui.accent.r, view.ui.accent.g, view.ui.accent.b, 0.55) }
                                        GradientStop { position: 1; color: view.ui.accent }
                                    }
                                }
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
