// Today: the popout the bar's clock, weather and media open (it replaces the old dashboard,
// Modules/DDash). It reads the calendar (CalendarService), the weather (WeatherService) and
// what's playing (MprisController) into TodayView.
//
// DMSShell creates it in the `dankDashPopoutLoader` Loader and hands it to PopoutService as
// `dankDashPopout`, so PopoutService.openDankDash / toggleDankDash / closeDankDash, the bar
// (ArchelonBarWindow.triggerDashTab) and `archelon-shell ipc call dash open|toggle|close` open this
// one. It keeps the old dashboard's handles: `dashVisible` (PopoutManager opens and closes
// it through that), `requestTab(tab)` (Today has one page, so any tab opens it) and
// `editMode` (no edit mode; ignored).
import QtQuick
import Quickshell.Services.Mpris
import qs.Common
import qs.DCommon.Common
import qs.Services
import qs.Widgets
import "popouts.js" as P

DPopout {
    id: root

    layerNamespace: "archelon:today"
    fullHeightSurface: true
    contentHandlesKeys: true
    closesWithSource: false

    property bool dashVisible: false
    property var triggerScreen: null
    property bool editMode: false

    popupWidth: 660
    popupHeight: contentLoader.item ? contentLoader.item.implicitHeight : 520
    triggerWidth: 80
    positioning: ""
    screen: triggerScreen
    shouldBeVisible: false

    function requestTab(tab) {
    }

    onDashVisibleChanged: {
        if (dashVisible) {
            if (!shouldBeVisible)
                open();
            return;
        }
        editMode = false;
        if (shouldBeVisible)
            close();
    }
    onBackgroundClicked: dashVisible = false
    onPopoutClosed: dashVisible = false

    onShouldBeVisibleChanged: {
        if (!shouldBeVisible)
            return;
        now = new Date();
        selected = now;
        month = new Date(now.getFullYear(), now.getMonth(), 1);
        Qt.callLater(() => contentLoader.item?.forceActiveFocus());
    }

    // ---- What it shows ----

    property date now: new Date()
    property date selected: new Date()
    property date month: new Date(now.getFullYear(), now.getMonth(), 1)

    Timer {
        interval: 30000
        repeat: true
        running: root.shouldBeVisible
        onTriggered: root.now = new Date()
    }

    readonly property var ui: ({
        surface: Theme.surfaceContainer,
        alpha: SettingsData.popupTransparency,
        text: Theme.surfaceText,
        muted: Theme.surfaceVariantText,
        accent: Theme.primary,
        onAccent: Theme.primaryText,
        danger: Theme.error,
        font: Theme.fontFamily,
        mono: Theme.monoFontFamily,
        iconFont: Fonts.icons,
        radius: Theme.cornerRadius
    })

    readonly property int weekStart: SettingsData.firstDayOfWeek >= 0 && SettingsData.firstDayOfWeek < 7 ? SettingsData.firstDayOfWeek : Qt.locale().firstDayOfWeek % 7

    // The calendar: load the six weeks shown whenever the month changes.
    readonly property bool calendarOn: CalendarService.calendarAvailable
    function loadMonth() {
        if (!calendarOn || !shouldBeVisible)
            return;
        const cells = P.monthGrid(month.getFullYear(), month.getMonth(), weekStart);
        const end = new Date(cells[41].date);
        end.setHours(23, 59, 59);
        CalendarService.loadEvents(cells[0].date, end);
    }
    onMonthChanged: loadMonth()
    onCalendarOnChanged: loadMonth()
    Component.onCompleted: loadMonth()

    readonly property var eventDays: {
        const all = CalendarService.eventsByDate || {};
        const days = {};
        for (const k in all)
            if ((all[k] || []).length)
                days[k] = true;
        return days;
    }
    function clock(d) {
        return Qt.formatTime(d, SettingsData.use24HourClock ? "HH:mm" : "h:mm AP");
    }
    readonly property var events: {
        CalendarService.eventsByDate;
        return CalendarService.getEventsForDate(selected).map(e => ({
                    time: e.allDay ? "All day" : e.start ? clock(new Date(e.start)) : "",
                    title: e.title || "",
                    place: e.location || "",
                    color: e.color || ""
                }));
    }

    // The weather, while open.
    property bool weatherRef: false
    readonly property bool wantWeather: shouldBeVisible && SettingsData.weatherEnabled
    onWantWeatherChanged: {
        if (wantWeather === weatherRef)
            return;
        weatherRef = wantWeather;
        if (wantWeather)
            WeatherService.addRef();
        else
            WeatherService.removeRef();
    }
    Component.onDestruction: if (weatherRef) WeatherService.removeRef()

    function temp(c, f) {
        return (SettingsData.useFahrenheit ? f : c) + "°";
    }
    readonly property var weather: {
        if (!SettingsData.weatherEnabled)
            return { state: "off" };
        const w = WeatherService.weather;
        if (!w || !w.available)
            return { state: "loading" };
        const today = (w.forecast || [])[0];
        const hourly = w.hourlyForecast || [];
        const from = w.currentHourIndex != null ? w.currentHourIndex + 1 : hourly.findIndex(h => new Date(h.rawTime) > new Date());
        const hours = (from >= 0 ? hourly.slice(from, from + 6) : []).map(h => ({
                    time: clock(new Date(h.rawTime)),
                    icon: WeatherService.getWeatherIcon(h.wCode, h.isDay),
                    temp: temp(h.temp, h.tempF)
                }));
        const days = (w.forecast || []).slice(0, 5).map((d, i) => ({
                    day: i === 0 ? "Today" : i === 1 ? "Tomorrow" : Qt.formatDate(new Date(d.rawDate + "T12:00:00"), "dddd"),
                    icon: WeatherService.getWeatherIcon(d.wCode, true),
                    low: temp(d.tempMin, d.tempMinF),
                    high: temp(d.tempMax, d.tempMaxF),
                    rain: d.precipitationProbability || 0
                }));
        return {
            state: "ok",
            icon: WeatherService.getWeatherIcon(w.wCode, w.isDay),
            temp: temp(w.temp, w.tempF),
            condition: WeatherService.getWeatherCondition(w.wCode),
            place: w.city || "",
            high: today ? temp(today.tempMax, today.tempMaxF) : "",
            low: today ? temp(today.tempMin, today.tempMinF) : "",
            hours: hours,
            days: days
        };
    }

    readonly property var media: {
        const p = MprisController.activePlayer;
        if (!p || !(p.trackTitle || MprisController.stableTitle))
            return null;
        return {
            title: MprisController.stableTitle || p.trackTitle,
            artist: MprisController.stableArtist || p.trackArtist || "",
            art: p.trackArtUrl || "",
            playing: p.playbackState === MprisPlaybackState.Playing,
            canPrev: p.canGoPrevious,
            canNext: p.canGoNext
        };
    }

    function mediaCommand(what) {
        const player = MprisController.activePlayer;
        if (!player)
            return;
        if (what === "toggle" && player.canTogglePlaying)
            player.togglePlaying();
        else if (what === "previous" && player.canGoPrevious)
            player.previous();
        else if (what === "next" && player.canGoNext)
            player.next();
    }

    content: Component {
        TodayView {
            ui: root.ui
            now: root.now
            month: root.month
            selected: root.selected
            weekStart: root.weekStart
            weekNumbers: SettingsData.showWeekNumber
            calendarAvailable: root.calendarOn
            eventDays: root.eventDays
            events: root.events
            weather: root.weather
            media: root.media

            onMonthShift: delta => root.month = new Date(root.month.getFullYear(), root.month.getMonth() + delta, 1)
            onGoToday: {
                root.month = new Date(root.now.getFullYear(), root.now.getMonth(), 1);
                root.selected = root.now;
            }
            onDaySelected: day => {
                root.selected = day;
                if (day.getMonth() !== root.month.getMonth())
                    root.month = new Date(day.getFullYear(), day.getMonth(), 1);
            }
            onMediaCommand: what => root.mediaCommand(what)
            onSettingsPage: where => {
                root.dashVisible = false;
                Qt.callLater(() => PopoutService.openSettingsWithTab(where));
            }
            onCloseRequested: root.dashVisible = false
        }
    }
}
