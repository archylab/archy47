import QtQuick
import qs.Common
import qs.Services
import qs.Modules.BuiltinDesktopPlugins

Loader {
    id: root

    required property string widgetType
    required property DesktopWidgetGeometry geometry
    property string instanceId: ""
    property var instanceData: null
    property var screen: null
    property bool lockScreen: false
    property var lockHost: null
    property bool persistDefaults: true

    readonly property bool isInstance: instanceId !== "" && instanceData !== null
    readonly property var activeComponent: {
        switch (widgetType) {
        case "desktopClock":
            return clockComponent;
        case "systemMonitor":
            return systemMonitorComponent;
        case "archelonAgentUsage":
            return archelonAgentUsageComponent;
        case "archelonClock":
            return archelonClockComponent;
        case "archelonWeather":
            return archelonWeatherComponent;
        case "archelonMedia":
            return archelonMediaComponent;
        case "archelonCalendar":
            return archelonCalendarComponent;
        case "archelonBattery":
            return archelonBatteryComponent;
        case "archelonSystem":
            return archelonSystemComponent;
        case "archelonNote":
            return archelonNoteComponent;
        case "archelonTimer":
            return archelonTimerComponent;
        }
        // An Archelon plugin's widget: "plugin:<plugin>:<widget>".
        if (/^plugin:/.test(widgetType))
            return archelonPluginComponent;
        return null;
    }
    readonly property real contentMinWidth: item?.minWidth ?? 100
    readonly property real contentMinHeight: item?.minHeight ?? 100
    readonly property bool contentForceSquare: item?.forceSquare ?? false
    readonly property bool contentResizable: item?.resizable ?? true
    readonly property real contentDefaultWidth: item?.defaultWidth ?? ((item?.implicitWidth ?? 0) > 0 ? item.implicitWidth : 280)
    readonly property real contentDefaultHeight: item?.defaultHeight ?? ((item?.implicitHeight ?? 0) > 0 ? item.implicitHeight : 180)
    readonly property bool acceptsKeyboardFocus: item?.acceptsKeyboardFocus ?? false

    property Component clockComponent: Component {
        DesktopClockWidget {}
    }

    property Component systemMonitorComponent: Component {
        SystemMonitorWidget {}
    }

    property Component archelonAgentUsageComponent: Component {
        ArchelonAgentUsageWidget {}
    }

    property Component archelonClockComponent: Component {
        ArchelonClockWidget {}
    }

    property Component archelonWeatherComponent: Component {
        ArchelonWeatherWidget {}
    }

    property Component archelonMediaComponent: Component {
        ArchelonMediaWidget {}
    }

    property Component archelonCalendarComponent: Component {
        ArchelonCalendarWidget {}
    }

    property Component archelonBatteryComponent: Component {
        ArchelonBatteryWidget {}
    }

    property Component archelonSystemComponent: Component {
        ArchelonSystemWidget {}
    }

    property Component archelonNoteComponent: Component {
        ArchelonNoteWidget {}
    }

    property Component archelonTimerComponent: Component {
        ArchelonTimerWidget {}
    }

    property Component archelonPluginComponent: Component {
        ArchelonPluginWidget {}
    }

    onInstanceDataChanged: {
        if (!item || item.instanceData === undefined)
            return;
        item.instanceData = instanceData;
    }

    sourceComponent: activeComponent
    // The lock surface is presented as one frame, so its widgets must not fade in after the background.
    opacity: lockScreen ? 1 : 0

    NumberAnimation {
        id: revealFade
        target: root
        property: "opacity"
        from: 0
        to: 1
        duration: Theme.mediumDuration
        easing.type: Theme.standardEasing
    }

    onLoaded: {
        if (!item)
            return;
        if (!lockScreen)
            revealFade.restart();
        if (item.instanceId !== undefined)
            item.instanceId = root.instanceId;
        if (item.instanceData !== undefined)
            item.instanceData = root.instanceData;
        if (item.lockScreen !== undefined)
            item.lockScreen = root.lockScreen;
        if (item.widgetKey !== undefined)
            item.widgetKey = root.widgetType;
        if (item.lockHost !== undefined)
            item.lockHost = root.lockHost;
        if (root.persistDefaults)
            geometry.saveDefaultGeometry(item.defaultWidth ?? item.widgetWidth ?? 280, item.defaultHeight ?? item.widgetHeight ?? 180);
        if (item.widgetWidth !== undefined)
            item.widgetWidth = Qt.binding(() => root.width);
        if (item.widgetHeight !== undefined)
            item.widgetHeight = Qt.binding(() => root.height);
        if (item.screen !== undefined)
            item.screen = Qt.binding(() => root.screen);
        if (item.requestResize !== undefined)
            item.requestResize = geometry.requestResize;
        if (item.clearResize !== undefined)
            item.clearResize = geometry.clearResize;
    }
}
