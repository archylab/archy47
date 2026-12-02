// archelonAgents: how much of each AI agent's plan is used (from
// /usr/local/bin/archelon-agent-usage). On the bar: each provider's mark and its highest
// limit, side by side (warning colours from 70 %). The popout has a card per agent: its
// mark and maker, its highest limit large, then a meter per limit with when it resets.
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.WidgetKit
import qs.Widgets
import ".."

ArchelonBarWidget {
    id: root
    implicitWidth: cell.implicitWidth

    property var agents: []
    property real nowSec: Date.now() / 1000
    // The agents with numbers, each with `peak`: its highest limit.
    readonly property var measured: agents.filter(a => (a.meters || []).length > 0)
        .map(a => Object.assign({}, a, { peak: Math.max(...a.meters.map(m => m.percent || 0)) }))

    function refresh() {
        Proc.runCommand("archelonAgents.usage", ["/usr/local/bin/archelon-agent-usage"], (stdout, code) => {
            if (!root)
                return;     // the answer came after the bar let go of this widget
            try {
                root.agents = JSON.parse(stdout).agents || [];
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

    // The cell is the hover, the pressed look and the click; what it shows is drawn over it.
    BarCell {
        id: cell
        ui: root.ui
        icon: root.measured.length ? "" : "smart_toy"
        quiet: true
        implicitWidth: (root.measured.length ? marks.implicitWidth : root.ui.m.icon) + root.ui.m.pad * 2
        open: agentsPopout.shouldBeVisible
        onClicked: button => root.activate(button)

        Row {
            id: marks
            anchors.centerIn: parent
            spacing: 12

            Repeater {
                model: root.measured

                Row {
                    id: one
                    required property var modelData
                    readonly property color level: modelData.peak >= 90 ? root.ui.danger : modelData.peak >= 70 ? root.ui.warn : root.ui.text
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5

                    AgentMark {
                        anchors.verticalCenter: parent.verticalCenter
                        agent: one.modelData.id
                        size: Math.round(root.ui.m.text * 1.05)
                        ink: root.ui.text
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(one.modelData.peak) + "%"
                        font.family: root.ui.mono
                        font.pixelSize: root.ui.m.text
                        color: one.level
                    }
                }
            }
        }
    }

    function activate(button) {
        agentsPopout.triggerScreen = root.barScreen;
        root.bar.ensureVisible(root);
        if (root.bar.positionPopout(agentsPopout, root, root.section))
            PopoutManager.requestPopout(agentsPopout, undefined, "archelonAgents:" + root.bar.barId);
    }

    // The popout is this widget's own (WidgetKit's WidgetPopout).
    WidgetPopout {
        id: agentsPopout
        layerNamespaceSuffix: "archelon-agents"
        contentWidth: 380
        contentHeight: 700
        popoutContent: Component {
            PopoutComponent {
                id: pop
                headerText: "Agents"
                detailsText: "How much of each plan you've used"

                Component.onCompleted: { root.nowSec = Date.now() / 1000; root.refresh(); }

                Flickable {
                    width: parent.width
                    // Its own content's height, up to 600 (then it scrolls). Not the popout's:
                    // the popout takes its height from this, so that grew without end until
                    // the GPU gave up and the shell crashed.
                    height: Math.min(list.implicitHeight, 600)
                    contentHeight: list.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: list
                        width: parent.width
                        spacing: Theme.spacingS

                        StyledText {
                            visible: root.agents.length === 0
                            text: "No AI agents found. Claude Code, Codex, Grok and Antigravity show up here once you've signed in and used them."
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
                                readonly property var meters: modelData.meters || []
                                readonly property real peak: meters.length ? Math.max(...meters.map(m => m.percent || 0)) : -1
                                width: list.width
                                height: cardCol.implicitHeight + 28
                                radius: Theme.cornerRadius
                                color: Theme.cardSurface
                                border.width: 1
                                border.color: Theme.withAlpha(Theme.surfaceText, 0.06)

                                Column {
                                    id: cardCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 14
                                    spacing: 12

                                    // Its mark on a tile, its name over its maker, its highest limit.
                                    Item {
                                        width: parent.width
                                        height: 36

                                        Rectangle {
                                            id: tile
                                            width: 36
                                            height: 36
                                            radius: Math.min(Theme.cornerRadius, 10)
                                            color: Theme.withAlpha(Theme.surfaceText, 0.07)
                                            AgentMark {
                                                id: logo
                                                anchors.centerIn: parent
                                                agent: card.modelData.id
                                                size: 18
                                                ink: Theme.surfaceText
                                            }
                                        }
                                        Column {
                                            anchors.left: tile.right
                                            anchors.leftMargin: 12
                                            anchors.right: big.left
                                            anchors.rightMargin: 8
                                            anchors.verticalCenter: parent.verticalCenter
                                            spacing: 1
                                            StyledText {
                                                width: parent.width
                                                text: card.modelData.name
                                                font.pixelSize: Theme.fontSizeMedium
                                                font.weight: Font.Medium
                                                color: Theme.surfaceText
                                                elide: Text.ElideRight
                                            }
                                            StyledText {
                                                width: parent.width
                                                text: [logo.maker, card.modelData.updated ? "updated " + root.ago(card.modelData.updated) : ""].filter(t => t).join("  ·  ")
                                                font.pixelSize: Theme.fontSizeSmall
                                                color: Theme.withAlpha(Theme.surfaceText, 0.45)
                                                elide: Text.ElideRight
                                            }
                                        }
                                        StyledText {
                                            id: big
                                            visible: card.peak >= 0
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: Math.round(card.peak) + "%"
                                            fontToken: "display"
                                            font.pixelSize: 24
                                            font.weight: Font.Light
                                            font.features: { "tnum": 1 }
                                            color: card.peak >= 70 ? root.levelColor(card.peak) : Theme.surfaceText
                                        }
                                    }

                                    Repeater {
                                        model: card.meters

                                        Column {
                                            id: meterCol
                                            required property var modelData
                                            width: cardCol.width
                                            spacing: 6

                                            RowLayout {
                                                width: parent.width
                                                spacing: 8
                                                StyledText {
                                                    text: meterCol.modelData.label
                                                    font.pixelSize: Theme.fontSizeSmall
                                                    color: Theme.withAlpha(Theme.surfaceText, 0.7)
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }
                                                StyledText {
                                                    visible: !!meterCol.modelData.resetsAt
                                                    text: root.until(meterCol.modelData.resetsAt)
                                                    font.pixelSize: Theme.fontSizeSmall
                                                    color: Theme.withAlpha(Theme.surfaceText, 0.4)
                                                }
                                                StyledText {
                                                    visible: card.meters.length > 1
                                                    text: Math.round(meterCol.modelData.percent) + "%"
                                                    font.pixelSize: Theme.fontSizeSmall
                                                    font.weight: Font.Medium
                                                    font.features: { "tnum": 1 }
                                                    color: meterCol.modelData.percent >= 70 ? root.levelColor(meterCol.modelData.percent) : Theme.surfaceText
                                                    horizontalAlignment: Text.AlignRight
                                                    Layout.preferredWidth: 40
                                                }
                                            }
                                            Rectangle {
                                                width: parent.width
                                                height: 4
                                                radius: 2
                                                color: Theme.withAlpha(Theme.surfaceText, 0.09)
                                                Rectangle {
                                                    width: meterCol.modelData.percent <= 0 ? 0 : Math.max(height, parent.width * Math.min(1, meterCol.modelData.percent / 100))
                                                    height: parent.height
                                                    radius: 2
                                                    color: root.levelColor(meterCol.modelData.percent)
                                                    Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                                                }
                                            }
                                        }
                                    }

                                    StyledText {
                                        visible: !!card.modelData.note
                                        text: card.modelData.note || ""
                                        font.pixelSize: Theme.fontSizeSmall
                                        color: Theme.withAlpha(Theme.surfaceText, 0.5)
                                        wrapMode: Text.WordWrap
                                        width: parent.width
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
