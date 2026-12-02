pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.Services

// Per-output ICC profiles and colour temperature need a wlr-gamma-control client,
// which the shell doesn't have, so no output reports
// ICC support and Settings › Displays hides those two rows. (Hyprland's own
// colour management, in the same page, is unaffected.)
Singleton {
    id: root

    readonly property bool available: false
    property var status: ({})     // outputName -> ICCStatus {path, description, version, colorSpace, hasVCGT, active}
    property var outputNames: []  // outputs that accept ICC profiles: none
    property var outputTemps: ({}) // outputName -> color temperature (K)

    function requestStatus() {
    }

    function _unavailable() {
        ToastService.showError(I18n.tr("ICC Error", "Toast title when an ICC IPC request fails"), I18n.tr("Colour profiles aren't available in this version of Archelon Shell"));
    }

    function applyICC(outputName, iccPath) {
        _unavailable();
    }

    function removeICC(outputName) {
        _unavailable();
    }

    function setOutputTemp(outputName, temp) {
        _unavailable();
    }
}
