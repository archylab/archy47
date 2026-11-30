// Archy47: its own updates on Settings > Software updates, in place of the shell's
// self-update card (Archy47 pins and builds the shell itself). Shows the version and
// commit this computer runs and whether the Archy47 repo has moved on; Update runs
// archy47-update in a terminal (like Update in the launcher). Data: archy47-update --status.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Widgets
import qs.Modules.Settings.Widgets

SettingsCard {
    id: card

    width: parent?.width ?? 0
    title: "Archy47"
    iconName: "system_update_alt"
    settingKey: "softwareUpdatesArchy47"
    tags: ["archy47", "update", "version", "release", "migrations", "automatic"]

    readonly property string updater: "/usr/local/bin/archy47-update"
    property var status: null
    property bool checking: false
    property string failure: ""
    property real checkedAt: 0

    readonly property bool newRelease: status !== null && status.latest !== "" && status.latest !== status.version
    readonly property bool needed: status?.needed === true

    function check() {
        if (statusProc.running)
            return;
        checking = true;
        statusProc.running = true;
    }

    function update() {
        Quickshell.execDetached(["ghostty", "--title=Update Archy47", "--wait-after-command=true", "-e", updater]);
    }

    function headline() {
        if (failure !== "")
            return "Couldn't check: " + failure;
        if (status === null)
            return checking ? "Checking..." : "Not checked yet";
        if (newRelease)
            return "Archy47 " + status.latest + " is out";
        if (status.behind > 0)
            return status.behind === 1 ? "1 new change in Archy47" : status.behind + " new changes in Archy47";
        if (status.pending > 0)
            return status.pending === 1 ? "1 fix to apply" : status.pending + " fixes to apply";
        if (status.system !== status.version)
            return "Finish updating to " + status.version;
        return "Up to date";
    }

    function details() {
        if (status === null)
            return "";
        const when = checkedAt > 0 ? " · checked " + new Date(checkedAt).toLocaleTimeString(Qt.locale(), Locale.ShortFormat) : "";
        return "v" + status.version + " (" + status.commit + ")" + when;
    }

    Component.onCompleted: check()

    // Look again while the page is open: an update in the terminal changes the answer.
    Timer {
        interval: 30000
        repeat: true
        running: card.visible
        onTriggered: card.check()
    }

    Process {
        id: statusProc
        command: [card.updater, "--status"]

        property string collected: ""

        stdout: StdioCollector {
            onStreamFinished: statusProc.collected = text || ""
        }

        onExited: exitCode => {
            card.checking = false;
            try {
                card.status = JSON.parse(statusProc.collected);
                card.failure = "";
                card.checkedAt = Date.now();
            } catch (e) {
                card.failure = exitCode === 0 ? "unexpected answer from archy47-update" : "archy47-update --status failed (" + exitCode + ")";
            }
        }
    }

    Process {
        id: autoProc
        onExited: card.check()
    }

    SettingsRow {
        title: card.headline()
        titleColor: card.failure !== "" ? Theme.error : contentColor
        subtitle: card.details()
        iconName: card.failure !== "" ? "error_outline" : card.needed ? "system_update_alt" : "check_circle"
        iconColor: card.failure !== "" ? Theme.error : Theme.primary

        DActionButton {
            anchors.verticalCenter: parent.verticalCenter
            visible: card.needed
            enabled: !card.checking
            buttonSize: Theme.buttonHeightS
            iconName: "refresh"
            iconColor: Theme.surfaceText
            backgroundColor: SettingsMetrics.controlSurface
            tooltipText: I18n.tr("Check for updates")
            onClicked: card.check()
        }

        DButton {
            anchors.verticalCenter: parent.verticalCenter
            buttonHeight: Theme.buttonHeightS
            text: card.needed ? "Update" : I18n.tr("Check for updates")
            iconName: card.needed ? "system_update_alt" : "refresh"
            busy: card.checking
            enabled: !card.checking
            onClicked: card.needed ? card.update() : card.check()
        }
    }

    SettingsRow {
        visible: card.status !== null
        title: "Release notes"
        subtitle: card.newRelease ? "Archy47 " + card.status.latest : "Archy47 " + (card.status?.version ?? "")
        iconName: "article"
        clickable: true
        onClicked: Qt.openUrlExternally(card.status.notesUrl)
    }

    SettingsToggleRow {
        visible: card.status !== null
        text: "Update automatically"
        description: "Every hour: pull Archy47, apply its fixes and follow new releases. Asks for your password only when the system itself needs changing."
        checked: card.status?.auto === true
        onToggled: checked => {
            autoProc.command = [card.updater, "--auto", checked ? "on" : "off"];
            autoProc.running = true;
        }
    }
}
