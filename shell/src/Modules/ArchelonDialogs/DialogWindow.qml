// Archelon's dialogs: a card in the middle of the screen you're on, over a dimmed screen.
// Solid surface, a thin accent outline, Theme.cornerRadius, no shadow. Put one view in it
// (a views/ Sheet); it gets `ui` from here. open() / close(); a click outside the card
// asks to close with `dismissed()` (unless `modal`).
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.DCommon.Common

PanelWindow {
    id: win

    property bool shown: false
    property int cardWidth: 460
    property string layer: "archelon:dialog"
    property bool modal: false           // only the buttons close it
    property bool keyboard: true         // takes the keyboard while open
    property real topRatio: 0.5          // where the card sits: 0.5 is the middle
    property var targetScreen: null
    default property alias contentData: holder.data
    signal dismissed()

    readonly property var ui: ({
        surface: Theme.surfaceContainer,
        text: Theme.surfaceText,
        muted: Theme.surfaceVariantText,
        accent: Theme.primary,
        onAccent: Theme.primaryText,
        danger: Theme.error,
        font: Theme.fontFamily,
        mono: Theme.monoFontFamily,
        iconFont: Fonts.icons,
        radius: Theme.cornerRadius
    })

    function open() {
        targetScreen = CompositorService.getFocusedScreen() || Quickshell.screens[0] || null;
        shown = true;
        Qt.callLater(() => holder.forceActiveFocus());
    }
    function close() {
        shown = false;
    }

    screen: targetScreen
    visible: shown && targetScreen !== null
    anchors { top: true; bottom: true; left: true; right: true }
    exclusiveZone: -1
    WlrLayershell.namespace: layer
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible && keyboard ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    color: Qt.rgba(0, 0, 0, 0.32)

    MouseArea {
        anchors.fill: parent
        onClicked: if (!win.modal) win.dismissed()
    }

    Rectangle {
        id: card
        width: Math.min(win.cardWidth, win.width - 32)
        height: Math.min(holder.childrenRect.height, win.height - 48)
        x: Math.round((win.width - width) / 2)
        y: Math.max(24, Math.round((win.height - height) * win.topRatio))
        radius: win.ui.radius
        color: win.ui.surface
        border.width: 1
        border.color: Qt.rgba(win.ui.accent.r, win.ui.accent.g, win.ui.accent.b, 0.6)
        clip: true
        MouseArea { anchors.fill: parent; onClicked: {} }   // a click inside stays inside
        FocusScope {
            id: holder
            width: parent.width
            height: parent.height
            focus: true
        }
    }
}
