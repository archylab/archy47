// Predarch desktop widget: a fetch-style system card (user, kernel, uptime, packages).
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

    PixelPanel {
        title: (UserInfoService.username || "user") + "@" + (UserInfoService.hostname || "predarch")
        icon: "terminal"
        transparency: root.cfg.transparency ?? 0.8

        Column {
            anchors.fill: parent
            spacing: 4
            Repeater {
                model: [
                    ["OS", "Predarch"],
                    ["Kernel", root.info.kernel ?? ""],
                    ["Uptime", root.info.uptime ?? ""],
                    ["Packages", root.info.packages ?? ""],
                    ["Memory", root.info.memory ?? ""],
                    ["Shell", "Predarch Shell"]
                ]
                delegate: Row {
                    required property var modelData
                    spacing: 0
                    StyledText {
                        width: 90
                        text: parent.modelData[0]
                        color: Theme.primary
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.fontSizeMedium
                    }
                    StyledText {
                        text: parent.modelData[1]
                        color: Theme.surfaceText
                        font.family: Theme.monoFontFamily
                        font.pixelSize: Theme.fontSizeMedium
                    }
                }
            }
        }
    }
}
