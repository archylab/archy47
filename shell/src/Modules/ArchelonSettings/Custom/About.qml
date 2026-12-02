// System › About: Archelon's version (/usr/share/archelon/os-release), this computer's
// hardware, and the project page. The Quickshell version and the licence sit behind
// "More". Hardware (and `quickshell --version`) comes from one small read of /sys, /proc,
// lspci and df.
import QtQuick
import Quickshell.Io
import qs.Services
import "parts"

Column {
    id: list
    property var row: ({})
    property var ui: null
    property var controller: null

    width: parent ? parent.width : 400

    readonly property string projectUrl: "https://github.com/getarchelon/archelon-linux"
    property string version: ""
    property var hw: ({})
    property bool more: false

    FileView {
        path: "/usr/share/archelon/os-release"
        printErrors: false
        onLoaded: {
            const m = text().match(/^VERSION="?([^"\n]*)/m);
            list.version = m ? m[1] : "";
        }
    }
    Process {
        running: true
        command: ["sh", "-c", [
            'v=$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null); p=$(cat /sys/class/dmi/id/product_name 2>/dev/null)',
            'case "$v" in LENOVO) p=$(cat /sys/class/dmi/id/product_version 2>/dev/null);; esac',
            'echo "computer=$v $p"',
            'echo "cpu=$(grep -m1 "model name" /proc/cpuinfo | cut -d: -f2- | sed "s/^ *//") ($(nproc) threads)"',
            'command -v lspci >/dev/null && lspci -mm 2>/dev/null | grep -E "\\"(VGA|3D|Display)" | while IFS= read -r l; do echo "gpu=$(echo "$l" | cut -d\\" -f4) $(echo "$l" | cut -d\\" -f6)"; done',
            'awk "/MemTotal/{printf \\"memory=%.0f GB\\\\n\\", \\$2/1048576}" /proc/meminfo',
            'df -h --output=size,avail / 2>/dev/null | tail -1 | awk "{print \\"disk=\\" \\$1 \\" (\\" \\$2 \\" free)\\"}"',
            'echo "kernel=$(uname -r)"',
            'echo "host=$(cat /etc/hostname 2>/dev/null || uname -n)"',
            'echo "quickshell=$(quickshell --version 2>/dev/null | head -1 | cut -d" " -f2)"'
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: {
                const h = { gpu: [] };
                for (const line of text.split("\n")) {
                    const i = line.indexOf("=");
                    if (i < 0) continue;
                    const k = line.slice(0, i), v = line.slice(i + 1).replace(/\s+/g, " ").trim();
                    if (!v) continue;
                    if (k === "gpu") h.gpu.push(v.replace(/ Corporation| Integrated Graphics Controller|\[AMD\/ATI\] /g, " ").replace(/\s+/g, " ").trim());
                    else h[k] = k === "cpu" ? v.replace(/\((R|TM)\)/g, "").replace(/\s+/g, " ") : v;
                }
                list.hw = h;
            }
        }
    }

    // Archelon and its version.
    Item {
        width: list.width
        height: 92
        Image {
            id: logo
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            width: 56; height: 56
            sourceSize: Qt.size(112, 112)
            source: "file:///usr/share/archelon/logo-256.png"
            fillMode: Image.PreserveAspectFit
            smooth: true
        }
        Column {
            anchors.left: logo.right
            anchors.leftMargin: 16
            anchors.right: links.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Text { text: "Archelon" + (list.version ? " " + list.version : ""); font.family: list.ui.font; font.pixelSize: 20; font.weight: Font.DemiBold; color: list.ui.text }
            Text { width: parent.width; text: "Arch Linux with Hyprland"; font.family: list.ui.font; font.pixelSize: 13; color: list.ui.muted; elide: Text.ElideRight }
        }
        Row {
            id: links
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Pill { ui: list.ui; label: "Report a problem"; onClicked: Qt.openUrlExternally(list.projectUrl + "/issues") }
            Pill { ui: list.ui; label: "Project page"; primary: true; onClicked: Qt.openUrlExternally(list.projectUrl) }
        }
    }

    // The hardware.
    Repeater {
        model: [
            { icon: "computer", label: "Computer", value: list.hw.computer },
            { icon: "badge", label: "Name", value: list.hw.host },
            { icon: "memory", label: "Processor", value: list.hw.cpu },
            { icon: "videogame_asset", label: "Graphics", value: (list.hw.gpu || []).join("\n") },
            { icon: "memory_alt", label: "Memory", value: list.hw.memory },
            { icon: "hard_drive", label: "Storage", value: list.hw.disk },
            { icon: "terminal", label: "Kernel", value: list.hw.kernel }
        ].filter(r => !!r.value)
        Item {
            id: fact
            required property var modelData
            width: list.width
            height: Math.max(44, value.implicitHeight + 22)
            Rectangle { x: 16; width: parent.width - 32; height: 1; color: Qt.rgba(list.ui.text.r, list.ui.text.g, list.ui.text.b, 0.07) }
            Text {
                id: glyph
                x: 18; y: 11
                text: fact.modelData.icon
                font.family: list.ui.iconFont
                font.pixelSize: 20
                color: list.ui.muted
            }
            Text {
                x: 54; y: 12
                width: 110
                text: fact.modelData.label
                font.family: list.ui.font
                font.pixelSize: 13
                color: list.ui.muted
            }
            Text {
                id: value
                x: 170; y: 12
                width: list.width - 188
                text: fact.modelData.value
                wrapMode: Text.Wrap
                font.family: list.ui.font
                font.pixelSize: 13
                color: list.ui.text
            }
        }
    }

    Line {
        ui: list.ui
        icon: list.more ? "expand_less" : "more_horiz"
        title: "More"
        detail: list.more ? "" : "Quickshell version, licence"
        onClicked: list.more = !list.more
    }
    Line {
        visible: list.more
        ui: list.ui
        icon: "deployed_code"
        title: "Archelon Shell"
        detail: "Quickshell " + (list.hw.quickshell || "—")
    }
    Line {
        visible: list.more
        ui: list.ui
        icon: "gavel"
        title: "MIT licence"
        detail: "Built on its own fork of DankMaterialShell, with Quickshell"
        buttons: [{ label: "Read it", key: "licence" }]
        onClicked: Qt.openUrlExternally(list.projectUrl + "/blob/main/LICENSE")
        onPressed: Qt.openUrlExternally(list.projectUrl + "/blob/main/LICENSE")
    }
}
