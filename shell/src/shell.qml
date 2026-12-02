//@ pragma Env QT_WAYLAND_DISABLE_WINDOWDECORATION=1
//@ pragma Env QSG_RENDER_LOOP=threaded
//@ pragma Env QT_MEDIA_BACKEND=ffmpeg
//@ pragma Env QT_FFMPEG_ENCODING_HW_DEVICE_TYPES=vaapi
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Material
//@ pragma UseQApplication
//@ pragma AppId archelon.shell
//@ pragma RenderControl
//@ pragma DiskCache

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.Common
import qs.DCommon.Common as DC
import qs.Modules
import qs.Services

ShellRoot {
    id: entrypoint

    // Reloading in place when a file changes is for working on the shell only
    // (ARCHELON_SHELL_HOT_RELOAD=1). A reload tears every window down inside Qt, and that
    // aborts while Arch's Quickshell is built against an older Qt than the one installed:
    // every update (it replaces /usr/share/archelon/shell) took the shell down. Changes
    // apply with `archelon-shell restart`, which ends the process instead.
    readonly property bool hotReload: Quickshell.env("ARCHELON_SHELL_HOT_RELOAD") === "1"

    // Started by a systemd unit with Type=notify (and NotifyAccess=all): say we're up once
    // the shell has loaded, so the unit counts as started then, not at exec.
    readonly property bool shellReady: !!Quickshell.env("NOTIFY_SOCKET") && dmsShellLoader.status === Loader.Ready

    onShellReadyChanged: {
        if (shellReady)
            Quickshell.execDetached(["systemd-notify", "--ready", "--pid=" + Quickshell.processId]);
    }

    Binding {
        target: Quickshell
        property: "watchFiles"
        value: entrypoint.hotReload && !IdleService.isShellLocked
    }

    Component.onCompleted: {
        DC.Style.theme = Theme;
        DC.Style.settings = SettingsData;
        DC.I18n.backend = I18n;
        DC.Paths.backend = Paths;
        DC.Log.backend = Log;
        DC.Host.session = SessionService;
        DC.Host.cache = CacheData;
        DC.Host.files = FilesService;
        DC.Host.hyprlandFocusGrab = Qt.binding(() => CompositorService.useHyprlandFocusGrab);
        DC.Host.ownWindowDecorations = Qt.binding(() => SettingsData.floatingWindowTitleBars);
        void IconThemeService.ready;
        // Start SNI registration even when no tray widget is visible.
        void SystemTray.items;
        // Build the polkit agent here, outside incubation: first-touching it from a Connections target during DMSShell's async load crashed QQmlConnections::connectSignalsToMethods.
        void PolkitService.agent;
    }

    Loader {
        id: wallpaperLoader
        asynchronous: false

        sourceComponent: Scope {
            WallpaperBackground {}
        }
    }

    Loader {
        id: shellCoreLoader
        asynchronous: true
        source: "ShellCore.qml"
        onLoaded: dmsShellLoader.setSource("DMSShell.qml", {
            core: item
        })
    }

    Loader {
        id: dmsShellLoader
        asynchronous: true
    }
}
