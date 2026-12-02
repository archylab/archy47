import QtQuick

Loader {
    id: root

    property string instanceId: ""
    property var instanceData: null
    property var widgetDef: null
    property var parentModal: null
    readonly property string widgetType: instanceData?.widgetType ?? ""

    active: instanceData !== null
    sourceComponent: {
        switch (widgetType) {
        case "desktopClock":
            return clockSettings;
        case "systemMonitor":
            return systemMonitorSettings;
        // Lock screen pieces are set in Settings > Lock screen.
        case "lockAuth":
        case "lockNotifications":
        case "lockStatus":
        case "lockDate":
        case "lockPower":
        case "greeterSession":
            return null;
        default:
            return placementSettings;
        }
    }

    Component {
        id: clockSettings

        ClockSettings {
            instanceId: root.instanceId
            instanceData: root.instanceData
        }
    }

    Component {
        id: systemMonitorSettings

        SystemMonitorSettings {
            instanceId: root.instanceId
            instanceData: root.instanceData
        }
    }

    Component {
        id: placementSettings

        // Archelon's widgets and plugin widgets: placement only.
        DesktopWidgetInstanceSettings {
            instanceId: root.instanceId
            instanceData: root.instanceData
            showAppearance: false
        }
    }
}
