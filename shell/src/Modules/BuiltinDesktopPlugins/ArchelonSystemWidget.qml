// Archelon desktop widget: a fetch-style system card (kernel, uptime, packages, memory),
// as quiet label/value rows.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.DCommon.Widgets

Item {
    id: root

    property real widgetWidth: 320
    property real widgetHeight: 190
    property real defaultWidth: 320
    property real defaultHeight: 190
    property real minWidth: 240
    property real minHeight: 160
    property string instanceId: ""
    property var instanceData: null
    readonly property var cfg: instanceData?.config ?? ({})
    enabled: instanceData?.enabled ?? true

    property var info: ({})

    // One small read every minute: kernel, uptime, package count, memory.
    Process {
        id: probe
        command: ["sh", "-c", "uname -r; cut -d' ' -f1 /proc/uptime; (pacman -Qq 2>/dev/null | wc -l); awk '/MemTotal/{t=$2}/MemAvailable/{a=$2}END{printf \"%.1f/%.1f\", (t-a)/1048576, t/1048576}' /proc/meminfo"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n");
                const up = Math.floor(Number(l[1] || 0));
                const d = Math.floor(up / 86400), h = Math.floor(up % 86400 / 3600), m = Math.floor(up % 3600 / 60);
                root.info = {
                    "kernel": l[0] || "",
                    "uptime": (d ? d + "d " : "") + (h ? h + "h " : "") + m + "m",
                    "packages": l[2] || "",
                    "memory": (l[3] || "") + " GiB"
                };
            }
        }
    }
    Timer {
        interval: 60000
        running: root.visible
        repeat: true
        onTriggered: probe.running = true
    }

    ArchelonCard {
        title: (UserInfoService.username || "user") + "@" + (UserInfoService.hostname || "archelon")
        transparency: root.cfg.transparency ?? 0.72

        Column {
            anchors.fill: parent
            spacing: 0
            Repeater {
                model: [
                    ["OS", "Archelon"],
                    ["Kernel", root.info.kernel ?? ""],
                    ["Uptime", root.info.uptime ?? ""],
                    ["Packages", root.info.packages ?? ""],
                    ["Memory", root.info.memory ?? ""]
                ]
                delegate: Item {
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: parent.height / 5

                    Rectangle {
                        visible: parent.index > 0
                        anchors.top: parent.top
                        width: parent.width
                        height: 1
                        color: Theme.withAlpha(Theme.surfaceText, 0.06)
                    }
                    StyledText {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: parent.modelData[0]
                        color: Theme.withAlpha(Theme.surfaceText, 0.5)
                        font.pixelSize: Theme.fontSizeSmall + 1
                    }
                    StyledText {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: parent.modelData[1]
                        color: Theme.surfaceText
                        font.pixelSize: Theme.fontSizeSmall + 1
                        font.features: { "tnum": 1 }
                        wrapMode: Text.NoWrap
                    }
                }
            }
        }
    }
}
