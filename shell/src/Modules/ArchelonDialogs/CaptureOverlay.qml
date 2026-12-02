// The capture toolbar, as on a Mac (Cmd + Shift + 5): Alt + Shift + 5 or
// `archelon-shell ipc call capture toolbar` opens it on the focused screen (views/CaptureView:
// a screenshot or a recording of the entire screen, a window or a selection). It opens
// the way it was last used, with the same selection (CaptureService remembers). While a
// recording runs, the same key stops it instead (CaptureService.toolbar).
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.DCommon.Common
import "views"

Scope {
    id: root

    readonly property bool open: CaptureService.toolbarOpen
    property var targetScreen: null
    property var windows: []

    onOpenChanged: {
        if (!open)
            return;
        targetScreen = CompositorService.getFocusedScreen() ?? Quickshell.screens[0] ?? null;
        windows = [];
        windowsProc.running = true;
    }

    // The windows you can see on the target screen, from Hyprland, in its coordinates:
    // floating ones above tiled ones, then the most recently focused first.
    Process {
        id: windowsProc
        command: ["sh", "-c", "printf '{\"clients\":%s,\"monitors\":%s}' \"$(hyprctl clients -j)\" \"$(hyprctl monitors -j)\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = root.targetScreen;
                try {
                    const d = JSON.parse(text);
                    const shown = new Set();
                    for (const m of d.monitors) {
                        if (m.activeWorkspace)
                            shown.add(m.activeWorkspace.id);
                        if (m.specialWorkspace && m.specialWorkspace.id)
                            shown.add(m.specialWorkspace.id);
                    }
                    root.windows = d.clients
                        .filter(c => c.mapped && !c.hidden && c.workspace && shown.has(c.workspace.id))
                        .sort((a, b) => (Number(b.floating) - Number(a.floating)) || (a.focusHistoryID - b.focusHistoryID))
                        .map(c => ({ x: c.at[0] - (s?.x ?? 0), y: c.at[1] - (s?.y ?? 0), w: c.size[0], h: c.size[1] }))
                        .filter(c => s && c.x < s.width && c.y < s.height && c.x + c.w > 0 && c.y + c.h > 0);
                } catch (e) {
                    root.windows = [];
                }
            }
        }
    }

    PanelWindow {
        id: win
        visible: root.open && root.targetScreen !== null
        screen: root.targetScreen
        color: "transparent"
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "archelon:capture"
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        onVisibleChanged: if (visible) {
            const last = CaptureService.lastSelection;
            view.reset(last && last.screen === root.targetScreen?.name ? last : null);
            view.forceActiveFocus();
        }

        CaptureView {
            id: view
            anchors.fill: parent
            ui: ({
                surface: Theme.surfaceContainer, alpha: SettingsData.popupTransparency,
                text: Theme.surfaceText, muted: Theme.surfaceVariantText,
                accent: Theme.primary, onAccent: Theme.primaryText, danger: Theme.error,
                font: Theme.fontFamily, mono: Theme.monoFontFamily, iconFont: Fonts.icons, radius: Theme.cornerRadius
            })
            modeId: CaptureService.toolbarMode
            windows: root.windows
            onModePicked: id => CaptureService.toolbarMode = id
            onSelectionMoved: CaptureService.lastSelection = { screen: root.targetScreen?.name ?? "", x: sx, y: sy, w: sw, h: sh }
            onCloseRequested: CaptureService.toolbarOpen = false
            onChosen: (kind, x, y, w, h) => {
                const s = root.targetScreen;
                if (!s || w < 1 || h < 1)
                    return;
                if (modeId.endsWith("selection"))
                    CaptureService.lastSelection = { screen: s.name, x: x, y: y, w: w, h: h };
                CaptureService.capture(kind, s.x + x, s.y + y, w, h);
            }
        }
    }
}
