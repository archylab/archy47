// Predarch desktop widget: AI agent plan limits, one block per agent, a meter per limit.
// Data comes from /usr/local/bin/predarch-agent-usage (local files only; see that
// script for where each agent's numbers are read from). Same JSON as the bar panel.
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Common
import qs.DCommon.Widgets

Item {
    id: root

    property real widgetWidth: 320
    property real widgetHeight: 300
    property real defaultWidth: 320
    property real defaultHeight: 300
    property real minWidth: 240
    property real minHeight: 160
    property string instanceId: ""
    property var instanceData: null
    readonly property var cfg: instanceData?.config ?? ({})
    enabled: instanceData?.enabled ?? true

    // Hide agents that have no numbers (e.g. Grok) unless asked to show them.
    readonly property bool showEmpty: cfg.showEmpty ?? true
    property var agents: []
    property real nowSec: Date.now() / 1000

    function refresh() {
        Proc.runCommand("predarchAgentUsage." + instanceId, ["/usr/local/bin/predarch-agent-usage"], (stdout, code) => {
            try {
                root.agents = (JSON.parse(stdout).agents || []).filter(a => root.showEmpty || a.meters.length > 0);
            } catch (e) {
                root.agents = [];
            }
        }, 100);
    }

    function levelColor(p) {
        if (p >= 90) return Theme.error;
        if (p >= 70) return Theme.warning;
        return Theme.primary;
    }

    function until(epoch) {
        if (!epoch) return "";
        const s = Math.max(0, Math.round(epoch - root.nowSec));
        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
        if (d > 0) return d + "d " + h + "h";
        if (h > 0) return h + "h " + m + "m";
        return Math.max(1, m) + "m";
    }

    Timer {
        interval: 60000
        running: root.enabled
        repeat: true
        triggeredOnStart: true
        onTriggered: { root.nowSec = Date.now() / 1000; root.refresh(); }
    }

    PixelPanel {
        title: "Agents"
        icon: "smart_toy"
        transparency: root.cfg.transparency ?? 0.8

        StyledText {
            anchors.centerIn: parent
            visible: root.agents.length === 0
            text: "No AI agents found"
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeMedium
        }

        Flickable {
            anchors.fill: parent
            contentHeight: list.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: list
                width: parent.width
                spacing: 12

                Repeater {
                    model: root.agents

                    Column {
                        id: agent
                        required property var modelData
                        width: list.width
                        spacing: 5

                        StyledText {
                            text: agent.modelData.name
                            color: Theme.surfaceText
                            font.pixelSize: Theme.fontSizeMedium
                        }

                        StyledText {
                            visible: agent.modelData.meters.length === 0
                            width: parent.width
                            text: agent.modelData.note || ""
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                            wrapMode: Text.WordWrap
                        }

                        Repeater {
                            model: agent.modelData.meters

                            Column {
                                id: meter
                                required property var modelData
                                width: agent.width
                                spacing: 3

                                RowLayout {
                                    width: parent.width
                                    StyledText {
                                        text: meter.modelData.label
                                        color: Theme.surfaceVariantText
                                        font.pixelSize: Theme.fontSizeSmall
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                    StyledText {
                                        visible: !!meter.modelData.resetsAt
                                        text: root.until(meter.modelData.resetsAt)
                                        color: Theme.surfaceVariantText
                                        font.pixelSize: Theme.fontSizeSmall
                                    }
                                    StyledText {
                                        text: Math.round(meter.modelData.percent) + "%"
                                        color: root.levelColor(meter.modelData.percent)
                                        font.pixelSize: Theme.fontSizeSmall
                                        Layout.preferredWidth: 34
                                        horizontalAlignment: Text.AlignRight
                                    }
                                }

                                // Same rounded cells as the battery and clock widgets.
                                Row {
                                    id: cells
                                    width: parent.width
                                    height: 6
                                    spacing: 2
                                    readonly property int count: 20
                                    readonly property int lit: Math.ceil(meter.modelData.percent / 100 * count)
                                    Repeater {
                                        model: cells.count
                                        delegate: Rectangle {
                                            required property int index
                                            width: (cells.width - cells.spacing * (cells.count - 1)) / cells.count
                                            height: cells.height
                                            radius: 2
                                            color: index < cells.lit ? root.levelColor(meter.modelData.percent)
                                                                     : Theme.withAlpha(Theme.primary, 0.15)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
