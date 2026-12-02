# Archelon Shell

The desktop shell: bar, Beacon, Settings, control centre, notifications and indicators,
lock screen, Today and the other popouts, dialogs, desktop widgets and agent
spaces. Hyprland only. QML on
[Quickshell](https://quickshell.org), started by `archelon-shell` (`quickshell -p
/usr/share/archelon/shell`); there is no separate backend.

```
src/        the shell, all of it (QML, JS, assets, translations)
build.sh    src/ plus its fonts -> a runnable shell (the installer and archelon-update run it)
key.sh      a hash of what the shell is built from; a new one means rebuild
```

## Where it came from

A fork of DankMaterialShell's UI (Dux Modular Shell **v2.1.2**, with dux-qml-common at
`0877466a`), MIT licensed: `src/LICENSE` keeps the original copyright notice. Archelon's
own parts are named `Archelon*` (`Modules/Beacon`, `Modules/Settings/Archelon*`,
the desktop widgets in
`Modules/BuiltinDesktopPlugins/Archelon*`, ...); the rest is the fork, rebranded, and is
ours to change or remove. Pieces are replaced by Archelon's own over time and the old
code deleted, not hidden.

That replacement is done for everything you see: `Modules/ArchelonBar`, `ArchelonSettings`,
`ArchelonControlCenter`, `ArchelonNotifications` (with the indicators), `ArchelonLock`,
`ArchelonPopouts` (Today, battery, power menu, tray menus, ...), `ArchelonDialogs`
(clipboard, Wi-Fi password, process monitor, toasts, ...) and `Beacon`. The old DMS
bar, dashboard, island, dock, frame, control centre, notification centre, indicators, lock
screen, launcher, app drawer, welcome tour, its modals and its plugin system are gone, as
are the niri, Sway, MangoWC and labwc code paths (`CompositorService` still says which
compositor it found; every Hyprland path checks `isHyprland`, so the shell still loads
elsewhere, e.g. the headless test session). What remains from the fork is the plumbing those
use: `Common/`, `Services/`, `Widgets/`, the `DCommon` widget library, desktop widgets
(`WidgetKit`, `BuiltinDesktopPlugins`), `DisplayConfig`, `Notepad`, the wallpaper and the
workspace overview.

Internal names stay as upstream (types like `DankBar`, the `qs.*` imports, IPC targets,
settings keys in `~/.config/dms/settings.json`), so existing settings and binds keep working.

## Running it

The shell needs nothing but Quickshell and the programs it calls (matugen for colours,
cliphist and wl-clipboard for the clipboard history, ...). Upstream's Go backend (`dms`,
package `dux-shell`) is no longer used or installed, so the shell no longer follows its
releases.

```
archelon-shell run                         start it (Hyprland's autostart does this)
archelon-shell restart                     restart it (archelon-update does after a rebuild)
archelon-shell kill                        stop it
archelon-shell ipc call <target> <fn> ...  call its IPC (binds, scripts): `ipc show` lists them
```

## Working on it

`tools/distro-dev sync archelon` links `src/` into the running shell, so edits show after
`archelon-shell restart`. The fonts (Material Symbols, Google Sans Flex, Fira Code
Nerd Font) aren't in git; `build.sh` fetches them once from the pinned dux-qml-common commit.
