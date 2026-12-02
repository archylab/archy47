pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import "../Common/settings/SettingsSpec.js" as Spec

Singleton {
    id: root

    property var registeredWidgets: ({})
    property var registeredWidgetsList: []
    property bool editing: false
    property string libraryScreen: ""
    property string optionsScreen: ""
    property string optionsInstanceId: ""

    signal registryChanged

    onEditingChanged: {
        if (editing)
            return;
        libraryScreen = "";
        optionsScreen = "";
        optionsInstanceId = "";
    }

    function startEditing(screen, openLibrary) {
        libraryScreen = openLibrary ? (screen?.name ?? "") : "";
        editing = true;
    }

    function editOptions(screen, instanceId) {
        optionsScreen = screen?.name ?? "";
        optionsInstanceId = instanceId;
        startEditing(screen, false);
    }

    Component.onCompleted: {
        registerBuiltins();
        registerLockBuiltins();
    }

    function registerBuiltins() {
        registerWidget({
            id: "desktopClock",
            name: I18n.tr("Clock"),
            icon: "schedule",
            description: I18n.tr("Analog, digital, stacked, expressive, or overlapping clock", "Desktop clock widget description"),
            type: "builtin",
            component: "qs.Modules.BuiltinDesktopPlugins.DesktopClockWidget",
            lockOnly: true,
            settingsComponent: "qs.Modules.DesktopWidgetSettings.ClockSettings",
            greeter: true,
            defaultConfig: getDefaultClockConfig(),
            defaultSize: {
                width: 280,
                height: 180
            }
        });

        registerWidget({
            id: "systemMonitor",
            name: I18n.tr("System Monitor", "System monitor widget name"),
            icon: "monitoring",
            description: I18n.tr("CPU, memory, network, and disk monitoring", "System monitor widget description"),
            type: "builtin",
            component: "qs.Modules.BuiltinDesktopPlugins.SystemMonitorWidget",
            settingsComponent: "qs.Modules.DesktopWidgetSettings.SystemMonitorSettings",
            defaultConfig: getDefaultSystemMonitorConfig(),
            defaultSize: {
                width: 320,
                height: 480
            }
        });

        registerWidget({
            id: "archelonAgentUsage",
            name: "Agent Usage",
            icon: "smart_toy",
            description: "Plan limits for Claude, Codex, Antigravity and Grok",
            type: "builtin",
            component: "qs.Modules.BuiltinDesktopPlugins.ArchelonAgentUsageWidget",
            defaultConfig: {"transparency": 0.8},
            defaultSize: {"width": 340, "height": 300}
        });
        registerWidget({
            id: "archelonClock",
            name: "Clock",
            icon: "schedule",
            description: "Big time, the date, and how much of the day has gone",
            type: "builtin",
            component: "qs.Modules.BuiltinDesktopPlugins.ArchelonClockWidget",
            defaultConfig: {"transparency": 0.8},
            defaultSize: {"width": 340, "height": 190}
        });
        registerWidget({
            id: "archelonWeather",
            name: "Weather",
            icon: "partly_cloudy_day",
            description: "Current weather and how it feels outside",
            type: "builtin",
            component: "qs.Modules.BuiltinDesktopPlugins.ArchelonWeatherWidget",
            defaultConfig: {"transparency": 0.8},
            defaultSize: {"width": 300, "height": 170}
        });
        registerWidget({
            id: "archelonMedia",
            name: "Now Playing",
            icon: "music_note",
            description: "Track, artist, cover art and controls",
            type: "builtin",
            component: "qs.Modules.BuiltinDesktopPlugins.ArchelonMediaWidget",
            defaultConfig: {"transparency": 0.8},
            defaultSize: {"width": 340, "height": 150}
        });
        registerWidget({
            id: "archelonCalendar",
            name: "Calendar",
            icon: "calendar_month",
            description: "This month with today marked",
            type: "builtin",
            component: "qs.Modules.BuiltinDesktopPlugins.ArchelonCalendarWidget",
            defaultConfig: {"transparency": 0.8},
            defaultSize: {"width": 300, "height": 280}
        });
        registerWidget({
            id: "archelonBattery",
            name: "Battery",
            icon: "battery_full",
            description: "Charge and time remaining",
            type: "builtin",
            component: "qs.Modules.BuiltinDesktopPlugins.ArchelonBatteryWidget",
            defaultConfig: {"transparency": 0.8},
            defaultSize: {"width": 300, "height": 130}
        });
        registerWidget({
            id: "archelonSystem",
            name: "System Info",
            icon: "terminal",
            description: "User, kernel, uptime, packages and memory",
            type: "builtin",
            component: "qs.Modules.BuiltinDesktopPlugins.ArchelonSystemWidget",
            defaultConfig: {"transparency": 0.8},
            defaultSize: {"width": 320, "height": 190}
        });
        registerWidget({
            id: "archelonNote",
            name: "Sticky Note",
            icon: "sticky_note_2",
            description: "A note you type into; it saves itself",
            type: "builtin",
            component: "qs.Modules.BuiltinDesktopPlugins.ArchelonNoteWidget",
            defaultConfig: {"transparency": 0.8},
            defaultSize: {"width": 260, "height": 220}
        });
        registerWidget({
            id: "archelonTimer",
            name: "Focus Timer",
            icon: "timer",
            description: "25 minutes of focus, 5 minute breaks",
            type: "builtin",
            component: "qs.Modules.BuiltinDesktopPlugins.ArchelonTimerWidget",
            defaultConfig: {"transparency": 0.8},
            defaultSize: {"width": 300, "height": 160}
        });
    }

    function registerLockBuiltins() {
        const lockWidget = (id, name, icon, greeter) => registerWidget({
                id: id,
                name: name,
                icon: icon,
                description: "",
                type: "builtin",
                lockOnly: true,
                greeter: greeter,
                defaultConfig: Spec.SPEC.lockScreenWidgetInstances.def.find(inst => inst.widgetType === id)?.config ?? {},
                defaultSize: {
                    width: 200,
                    height: 200
                }
            });
        lockWidget("lockDate", I18n.tr("Date"), "event", true);
        lockWidget("lockAuth", I18n.tr("Password"), "lock", true);
        lockWidget("lockNotifications", I18n.tr("Notifications"), "notifications", false);
        lockWidget("lockStatus", I18n.tr("Status"), "wifi", true);
        lockWidget("lockPower", I18n.tr("Power"), "power_settings_new", true);
        registerWidget({
            id: "greeterSession",
            name: I18n.tr("Session", "greeter session picker widget"),
            icon: "login",
            description: "",
            type: "builtin",
            lockOnly: true,
            greeterOnly: true,
            greeter: true,
            defaultConfig: Spec.greeterSessionDefault().config,
            defaultSize: {
                width: 200,
                height: 48
            }
        });
    }

    function getDefaultClockConfig() {
        return {
            style: "analog",
            transparency: 0.8,
            colorMode: "primary",
            customColor: "#ffffff",
            showDate: true,
            showAnalogNumbers: false,
            showAnalogSeconds: true,
            displayPreferences: ["all"]
        };
    }

    function getDefaultSystemMonitorConfig() {
        return {
            showHeader: true,
            transparency: 0.8,
            colorMode: "primary",
            customColor: "#ffffff",
            showCpu: true,
            showCpuGraph: true,
            showCpuTemp: true,
            showGpuTemp: false,
            gpuPciId: "",
            showMemory: true,
            showMemoryGraph: true,
            showNetwork: true,
            showNetworkGraph: true,
            showDisk: true,
            showTopProcesses: false,
            topProcessCount: 3,
            topProcessSortBy: "cpu",
            layoutMode: "auto",
            graphInterval: 60,
            displayPreferences: ["all"]
        };
    }

    function registerWidget(widgetDef) {
        if (!widgetDef?.id)
            return;

        const newMap = Object.assign({}, registeredWidgets);
        newMap[widgetDef.id] = widgetDef;
        registeredWidgets = newMap;
        _updateWidgetsList();
        registryChanged();
    }

    function unregisterWidget(widgetId) {
        if (!registeredWidgets[widgetId])
            return;

        const newMap = Object.assign({}, registeredWidgets);
        delete newMap[widgetId];
        registeredWidgets = newMap;
        _updateWidgetsList();
        registryChanged();
    }

    function getWidget(widgetType) {
        return registeredWidgets[widgetType] ?? null;
    }

    function getDefaultConfig(widgetType) {
        const widget = getWidget(widgetType);
        if (!widget)
            return {};

        switch (widgetType) {
        case "desktopClock":
            return getDefaultClockConfig();
        case "systemMonitor":
            return getDefaultSystemMonitorConfig();
        }
        return JSON.parse(JSON.stringify(widget.defaultConfig ?? {}));
    }

    function showsOnScreen(prefs, screen) {
        if (!Array.isArray(prefs) || prefs.length === 0 || prefs.includes("all"))
            return true;
        const screenKey = SettingsData.getScreenDisplayName(screen);
        return prefs.some(p => {
            if (typeof p === "string")
                return p === screenKey || p === screen?.name;
            return p?.name === screen?.name || p === screenKey;
        });
    }

    function getDefaultSize(widgetType) {
        const widget = getWidget(widgetType);
        return widget?.defaultSize ?? {
            width: 200,
            height: 200
        };
    }

    function _updateWidgetsList() {
        const result = [];
        for (const key in registeredWidgets) {
            result.push(registeredWidgets[key]);
        }
        result.sort((a, b) => {
            if (a.type === "builtin" && b.type !== "builtin")
                return -1;
            if (a.type !== "builtin" && b.type === "builtin")
                return 1;
            return (a.name || "").localeCompare(b.name || "");
        });
        registeredWidgetsList = result;
    }

    function getBuiltinWidgets() {
        return registeredWidgetsList.filter(w => w.type === "builtin" && !w.lockOnly);
    }

    function getDesktopWidgets() {
        return registeredWidgetsList.filter(w => !w.lockOnly);
    }

    function getLockWidgets() {
        // A plugin's widget only where its plugin.toml says (where = "lock").
        return registeredWidgetsList.filter(w => !w.greeterOnly && (w.type !== "archelon-plugin" || w.lock));
    }

    function getGreeterWidgets() {
        return registeredWidgetsList.filter(w => w.greeter);
    }

    function getListWidgets(listKey) {
        switch (listKey) {
        case "lockScreenWidgetInstances":
            return getLockWidgets();
        case "greeterWidgetInstances":
            return getGreeterWidgets();
        }
        return getDesktopWidgets();
    }

    function getAllWidgets() {
        return registeredWidgetsList;
    }
}
