// A look at the lock screen without locking: Settings › Lock & Login › "Preview the lock
// screen" (SessionService.lockEditorRequested) and `archelon-shell ipc call lock demo`. An ordinary
// overlay window, not a session lock; no Pam, so nothing typed goes anywhere. Esc or a
// click closes it.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services

Scope {
    id: root

    property bool demoActive: false

    function showDemo(greeter = false): void {
        demoActive = true;
    }

    function hideDemo(): void {
        demoActive = false;
    }

    Variants {
        model: root.demoActive ? ShellLayout.realScreens : []

        PanelWindow {
            id: win

            required property var modelData

            screen: modelData
            visible: true
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            WlrLayershell.namespace: "archelon:lock-preview"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusiveZone: -1
            WlrLayershell.keyboardFocus: PopoutManager.screenshotActive ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            color: "black"

            Loader {
                anchors.fill: parent
                focus: true
                source: Qt.resolvedUrl("ArchelonLockSurface.qml")
                onLoaded: {
                    item.preview = true;
                    item.screenName = Qt.binding(() => win.modelData?.name ?? "");
                    item.closeRequested.connect(() => root.hideDemo());
                    item.forceActiveFocus();
                }
                onStatusChanged: {
                    if (status === Loader.Error)
                        root.hideDemo();
                }
            }

            Text {
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.topMargin: 18
                text: "Preview. Press Esc or click to close."
                color: Theme.surfaceVariantText
                font.family: Theme.fontFamily
                font.pixelSize: 13
            }
        }
    }
}
