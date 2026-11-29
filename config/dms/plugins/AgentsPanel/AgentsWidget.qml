import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins

// Predarch agents panel: plan usage for each AI agent, read from local files by
// ~/.local/bin/predarch-agent-usage. The bar shows the highest limit in use.
PluginComponent {
    id: root

    layerNamespacePlugin: "predarch-agents"
    popoutWidth: 380
    popoutHeight: 460

    property var agents: []
    property var peak: null
    property real nowSec: Date.now() / 1000
    readonly property string home: Quickshell.env("HOME")

    function refresh() {
        Proc.runCommand("predarchAgents.usage", ["/usr/local/bin/predarch-agent-usage"], (stdout, code) => {
            try {
                const d = JSON.parse(stdout);
                root.agents = d.agents || [];
                root.peak = d.peak;
            } catch (e) {
                root.agents = [];
                root.peak = null;
            }
        }, 100);
    }

    function levelColor(p) {
        if (p === null || p === undefined) return Theme.onSurfaceVariant;
        if (p >= 90) return Theme.error;
        if (p >= 70) return Theme.warning;
        return Theme.primary;
    }

    function until(epoch) {
        if (!epoch) return "";
        let s = Math.max(0, Math.round(epoch - root.nowSec));
        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
        if (d > 0) return "resets in " + d + "d " + h + "h";
        if (h > 0) return "resets in " + h + "h " + m + "m";
        return "resets in " + Math.max(1, m) + "m";
    }

    function ago(epoch) {
        if (!epoch) return "";
        const s = Math.max(0, Math.round(root.nowSec - epoch));
        if (s < 90) return "just now";
        if (s < 5400) return Math.round(s / 60) + " min ago";
        if (s < 129600) return Math.round(s / 3600) + " h ago";
        return Math.round(s / 86400) + " days ago";
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: { root.nowSec = Date.now() / 1000; root.refresh(); }
    }

    horizontalBarPill: Component {
        Row {
            spacing: Theme.spacingXS
            DIcon {
                name: "smart_toy"
                size: root.iconSize
                color: root.peak !== null && root.peak >= 70 ? root.levelColor(root.peak) : Theme.onSurface
                anchors.verticalCenter: parent.verticalCenter
            }
            StyledText {
                visible: root.peak !== null
                text: Math.round(root.peak || 0) + "%"
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.onSurface
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    verticalBarPill: Component {
        Column {
            spacing: 2
            DIcon {
                name: "smart_toy"
                size: root.iconSize
                color: root.peak !== null && root.peak >= 70 ? root.levelColor(root.peak) : Theme.onSurface
                anchors.horizontalCenter: parent.horizontalCenter
            }
            StyledText {
                visible: root.peak !== null
                text: Math.round(root.peak || 0) + "%"
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.onSurface
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }

    popoutContent: Component {
        PopoutComponent {
            id: pop
            headerText: "Agents"
            detailsText: "Plan limits for your AI agents"
            showCloseButton: true

            Component.onCompleted: { root.nowSec = Date.now() / 1000; root.refresh(); }

            Flickable {
                width: parent.width
                height: root.popoutHeight - pop.headerHeight - pop.detailsHeight - consoleButton.height - Theme.spacingXL * 2
                contentHeight: list.implicitHeight
                clip: true

                Column {
                    id: list
                    width: parent.width
                    spacing: Theme.spacingS

                    StyledText {
                        visible: root.agents.length === 0
                        text: "No AI agents found. Install Claude Code, Codex or Grok."
                        color: Theme.onSurfaceVariant
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.WordWrap
                        width: parent.width
                    }

                    Repeater {
                        model: root.agents

                        Rectangle {
                            id: card
                            required property var modelData
                            width: list.width
                            height: cardCol.implicitHeight + Theme.spacingM * 2
                            radius: Theme.cornerRadius
                            color: Theme.cardSurface

                            Column {
                                id: cardCol
                                anchors.fill: parent
                                anchors.margins: Theme.spacingM
                                spacing: Theme.spacingS

                                RowLayout {
                                    width: parent.width
                                    StyledText {
                                        text: card.modelData.name
                                        font.pixelSize: Theme.fontSizeMedium
                                        font.weight: Font.Medium
                                        color: Theme.onSurface
                                        Layout.fillWidth: true
                                    }
                                    StyledText {
                                        visible: !!card.modelData.updated
                                        text: root.ago(card.modelData.updated)
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.onSurfaceVariant
                                    }
                                }

                                Repeater {
                                    model: card.modelData.meters

                                    Column {
                                        id: meterCol
                                        required property var modelData
                                        width: cardCol.width
                                        spacing: 4

                                        RowLayout {
                                            width: parent.width
                                            StyledText {
                                                text: meterCol.modelData.label
                                                font.pixelSize: Theme.fontSizeSmall
                                                color: Theme.onSurface
                                                Layout.fillWidth: true
                                            }
                                            StyledText {
                                                text: Math.round(meterCol.modelData.percent) + "%"
                                                font.pixelSize: Theme.fontSizeSmall
                                                font.weight: Font.Medium
                                                color: root.levelColor(meterCol.modelData.percent)
                                            }
                                        }
                                        Rectangle {
                                            width: parent.width
                                            height: 6
                                            radius: 3
                                            color: Theme.chipSurface
                                            Rectangle {
                                                width: parent.width * Math.min(1, meterCol.modelData.percent / 100)
                                                height: parent.height
                                                radius: 3
                                                color: root.levelColor(meterCol.modelData.percent)
                                            }
                                        }
                                        StyledText {
                                            visible: !!meterCol.modelData.resetsAt
                                            text: root.until(meterCol.modelData.resetsAt)
                                            font.pixelSize: Theme.fontSizeSmall
                                            color: Theme.onSurfaceVariant
                                        }
                                    }
                                }

                                StyledText {
                                    visible: !!card.modelData.note
                                    text: card.modelData.note || ""
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.onSurfaceVariant
                                    wrapMode: Text.WordWrap
                                    width: parent.width
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: consoleButton
                width: parent.width
                height: 40
                radius: Theme.cornerRadius
                color: Theme.chipSurface

                Row {
                    anchors.centerIn: parent
                    spacing: Theme.spacingS
                    DIcon { name: "terminal"; size: Theme.iconSizeSmall; color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                    StyledText { text: "Agent surface  (Super + A)"; color: Theme.onSurface; font.pixelSize: Theme.fontSizeMedium; anchors.verticalCenter: parent.verticalCenter }
                }

                StateLayer {
                    anchors.fill: parent
                    onClicked: {
                        Quickshell.execDetached(["/usr/local/bin/predarch-agent", "toggle"]);
                        if (pop.closePopout) pop.closePopout();
                    }
                }
            }
        }
    }
}
