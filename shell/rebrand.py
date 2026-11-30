#!/usr/bin/env python3
"""Turn an upstream Dux Modular Shell UI tree into Archy47 Shell, in place.

    python3 shell/rebrand.py <ui-dir> <archy47-version>

Only text people see is changed. Internal names (QML types like DankBar, import
paths, IPC targets, settings keys, the `dms` command, VERSION) stay as upstream, so
the shell keeps working with the installed `dms` backend. Every patch must apply
exactly; if upstream changed a spot, this stops with an error rather than guessing.
"""
import re
import sys
from pathlib import Path

ui = Path(sys.argv[1])
version = sys.argv[2]
done = []


def patch(rel, old, new, count=1):
    p = ui / rel
    s = p.read_text()
    n = s.count(old)
    if n != count:
        sys.exit(f"rebrand: {rel}: expected {count}x {old[:60]!r}, found {n} (upstream changed?)")
    p.write_text(s.replace(old, new))
    done.append(rel)


# 1. Every translated string, in every language, passes through I18n.tr / trFor.
#    Rename the product there, once, instead of editing ~130 strings and 40 catalogs.
BRAND = r'''
    // Archy47: show Archy47 names for the shell in every translated string.
    readonly property var _brandMap: [
        [/Dux Modular Shell/g, "Archy47 Shell"],
        [/DankMaterialShell/g, "Archy47 Shell"],
        [/\bDankBar\b/g, "Bar"],
        [/\bDankDash\b/g, "Dashboard"],
        [/\bDankIsland\b/g, "Island"],
        [/\bDMS\b/g, "Archy47"]
    ]
    function _brand(s) {
        if (typeof s !== "string" || s.indexOf("D") < 0)
            return s;
        for (const [re, to] of _brandMap)
            s = s.replace(re, to);
        return s;
    }

    function tr(term, context, isRealContext) {
        return _brand(_trRaw(term, context));
    }

    function _trRaw(term, context) {'''
patch("Common/I18n.qml", "\n    function tr(term, context, isRealContext) {", BRAND)
patch("Common/I18n.qml",
      '            if (hit)\n                return hit;\n        }\n        return tr(term, context);',
      '            if (hit)\n                return _brand(hit);\n        }\n        return tr(term, context);')

# 2. Product names that are not translated strings.
for rel in ["Modules/Settings/SoftwareUpdatesTab.qml", "Modules/ProcessList/SystemView.qml",
            "Modals/Greeter/GreeterWelcomePage.qml", "Modules/Settings/PluginsHubHeader.qml"]:
    s = (ui / rel).read_text()
    if '"Dux Modular Shell"' not in s:
        sys.exit(f"rebrand: {rel}: product name not found (upstream changed?)")
    (ui / rel).write_text(s.replace('"Dux Modular Shell"', '"Archy47 Shell"'))
    done.append(rel)
patch("Modules/ProcessList/SystemView.qml", '"DMS " + ShellVersionService.shellVersion',
      '"Archy47 Shell " + ShellVersionService.shellVersion')
patch("Modules/Settings/KeybindEditorDialog.qml", 'return "DMS";', 'return "Archy47";')

# 3. About page: Archy47 lockup and blurb. The donate button and GitHub link still go
#    to the upstream project, and say so, since that's who they support.
patch("Widgets/ReleaseHero.qml", 'brand: "dms"', 'brand: "archy47"')
# The version: what this system runs, read live from /etc/os-release (archy47-update
# rewrites it for a new release), so it never lags; the build's version until it loads.
patch("Widgets/ReleaseHero.qml", "import QtQuick\n", "import QtQuick\nimport Quickshell.Io\n")
patch("Widgets/ReleaseHero.qml",
      re.search(r'    accent: \{.*?\n    \}\n', (ui / "Widgets/ReleaseHero.qml").read_text(), re.S).group(0),
      '    id: hero\n'
      f'    property string osVersion: ""\n'
      f'    accent: osVersion !== "" ? osVersion : "{version}"\n'
      '    FileView {\n'
      '        id: osRelease\n'
      '        path: "/etc/os-release"\n'
      '        watchChanges: true\n'
      '        printErrors: false\n'
      '        onFileChanged: osRelease.reload()\n'
      '        onLoaded: {\n'
      '            const m = osRelease.text().match(/^VERSION="?([^"\\n]*)/m);\n'
      '            hero.osVersion = m ? m[1] : "";\n'
      '        }\n'
      '    }\n')
patch("Widgets/ReleaseHero.qml", "caption: ShellVersionService.shellCodename", 'caption: "Agentic Linux"')
# Settings > Software updates: Archy47's own updates (overlay Archy47UpdateCard.qml,
# archy47-update) instead of the shell's self-update card; Archy47 pins the shell.
tab = (ui / "Modules/Settings/SoftwareUpdatesTab.qml").read_text()
m = re.search(r'        SettingsCard \{\n            width: parent\.width\n            title: "Archy47 Shell"\n.*?'
              r'(?=        SettingsCard \{\n            width: parent\.width\n            visible: SystemUpdateService\.sysupdateAvailable)',
              tab, re.S)
if not m:
    sys.exit("rebrand: SoftwareUpdatesTab.qml: the shell update card not found (upstream changed?)")
patch("Modules/Settings/SoftwareUpdatesTab.qml", m.group(0), "        Archy47UpdateCard {}\n\n")
patch("Widgets/ReleaseHero.qml", 'symbol: "He"', 'symbol: "Pd"')
patch("Widgets/ReleaseHero.qml", "atomicNumber: 2", "atomicNumber: 46")
patch("Widgets/ReleaseHero.qml", 'atomicMass: "4.0026"', 'atomicMass: "106.42"')
patch("Modules/Settings/AboutTab.qml",
      'I18n.tr("Support DMS", "about page hero button, opens the Ko-fi donation page")',
      'I18n.tr("Support the upstream developers")')
about = (ui / "Modules/Settings/AboutTab.qml").read_text()
m = re.search(r"text: I18n\.tr\('DMS is a modern.*?\)\.arg\(.*?\)\.arg\(.*?\)\n", about, re.S)
if not m:
    sys.exit("rebrand: AboutTab.qml: about blurb not found (upstream changed?)")
patch("Modules/Settings/AboutTab.qml", m.group(0),
      "text: 'Archy47 Shell is the Archy47 desktop: the bar, launcher, notifications, lock screen "
      "and settings, in one place.<br/><br/>Based on the open-source "
      "<a href=\"https://github.com/duxlabs-dev/dux-shell\" style=\"text-decoration:none; "
      "color:' + Theme.primary + ';\">Dux Modular Shell</a> (MIT licence), built with Quickshell and Go.'\n")

# 4. Themes: Archy47 owns colours (archy47-theme), so the shell's own theme picker,
#    online theme registry, app-theming and injected-palette pages are replaced by one
#    Archy47 page (shell/overlay/), and their code is removed.
import shutil
overlay = Path(__file__).resolve().parent / "overlay"
for src in overlay.rglob("*"):
    if src.is_file():
        dst = ui / src.relative_to(overlay)
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        done.append(str(src.relative_to(overlay)))
for page in ["theme", "theme_apps", "palette_inject"]:
    s = (ui / "Modals/Settings/SettingsContent.qml").read_text()
    m = re.search(rf'"{page}": "[A-Za-z]+\.qml"', s)
    if not m:
        sys.exit(f"rebrand: SettingsContent.qml: page {page} not found (upstream changed?)")
    patch("Modals/Settings/SettingsContent.qml", m.group(0), f'"{page}": "Archy47ColorsTab.qml"')
for gone in ["Modules/Settings/ThemeColorsTab.qml", "Modules/Settings/ThemeBrowser.qml",
             "Modules/Settings/ThemeAppsTab.qml", "Modules/Settings/PaletteInjectTab.qml"]:
    for rel in [p for p in ui.rglob("*.qml") if p.name != Path(gone).name]:
        if Path(gone).stem in rel.read_text():
            sys.exit(f"rebrand: {Path(gone).name} still used by {rel.relative_to(ui)} (upstream changed?)")
    (ui / gone).unlink()
    done.append(gone)
# Settings sidebar: "Wallpaper & colors" becomes "Wallpaper"; app theming and palettes go.
patch("Common/SettingsTabs.qml", '"text": I18n.tr("Wallpaper & colors")', '"text": "Wallpaper"')
patch("Common/SettingsTabs.qml",
      'I18n.tr("Theme, palette, dark mode", "settings sidebar hint for the wallpaper and colors page")',
      '"Wallpaper, dark mode"')
for page in ["theme_apps", "palette_inject"]:
    patch("Common/SettingsTabs.qml", f'"id": "{page}",\n                    "advanced": true,',
          f'"id": "{page}",\n                    "hidden": true,')
# Wallpaper page: drop the "Theme & colors" link; the Dark mode link takes its space.
wp = "Modules/Settings/WallpaperColorsTab.qml"
patch(wp, 'settingKey: "themeNav"', 'settingKey: "themeNav"\n                            visible: false')
patch(wp, "readonly property real navRowHeight: (thumb.height - modeGroup.height - spacing - navGroup.spacing) / 2",
      "readonly property real navRowHeight: thumb.height - modeGroup.height - spacing")

patch("Common/SettingsTabs.qml", '"text": I18n.tr("Theme & colors"),', '"text": "Colours",')

# 5. No dock in Archy47: its settings page leaves the sidebar (the dock itself is
#    switched off by archy47-style).
patch("Common/SettingsTabs.qml", "    function isVisible(entry) {\n        if (!entry)\n            return false;",
      "    function isVisible(entry) {\n        if (!entry)\n            return false;\n"
      "        if (entry.archy47Hidden)\n            return false;")
patch("Common/SettingsTabs.qml", '"id": "dock",\n            "text": I18n.tr("Dock"),',
      '"id": "dock",\n            "archy47Hidden": true,\n            "text": I18n.tr("Dock"),')

# 6. Notifications the shell or the dms backend send as "DMS" show as "Archy47",
#    including ones already in the notification history.
ns = "Services/NotificationService.qml"
patch(ns, '            return notification.appName || "app";',
      '            return (notification.appName === "DMS" ? "Archy47" : notification.appName) || "app";')
patch(ns, '                    appName: item.appName || "",',
      '                    appName: (item.appName === "DMS" ? "Archy47" : item.appName) || "",')
for p in ui.rglob("*.qml"):
    s = p.read_text()
    if '"-a", "DMS"' in s:
        p.write_text(s.replace('"-a", "DMS"', '"-a", "Archy47"'))
        done.append(str(p.relative_to(ui)))

# 7. Archy47 desktop widgets (shell/overlay/Modules/BuiltinDesktopPlugins/Archy47*.qml),
#    registered next to the built-in clock and system monitor. Card style via Archy47Card.
WIDGETS = [
    # id, name, icon, description, width, height
    ("archy47AgentUsage", "Agent Usage", "smart_toy", "Plan limits for Claude, Codex, Antigravity and Grok", 340, 300),
    ("archy47Clock", "Clock", "schedule", "Big time, the date, and how much of the day has gone", 340, 190),
    ("archy47Weather", "Weather", "partly_cloudy_day", "Current weather and how it feels outside", 300, 170),
    ("archy47Media", "Now Playing", "music_note", "Track, artist, cover art and controls", 340, 150),
    ("archy47Calendar", "Calendar", "calendar_month", "This month with today marked", 300, 280),
    ("archy47Battery", "Battery", "battery_full", "Charge and time remaining", 300, 130),
    ("archy47System", "System Info", "terminal", "User, kernel, uptime, packages and memory", 320, 190),
    ("archy47Note", "Sticky Note", "sticky_note_2", "A note you type into; it saves itself", 260, 220),
    ("archy47Timer", "Focus Timer", "timer", "25 minutes of focus, 5 minute breaks", 300, 160),
]
reg = ""
for wid, name, icon, desc, w, h in WIDGETS:
    comp = "Archy47" + wid.removeprefix("archy47") + "Widget"
    reg += f'''
        registerWidget({{
            id: "{wid}",
            name: "{name}",
            icon: "{icon}",
            description: "{desc}",
            type: "builtin",
            component: "qs.Modules.BuiltinDesktopPlugins.{comp}",
            defaultConfig: {{"transparency": 0.8}},
            defaultSize: {{"width": {w}, "height": {h}}}
        }});'''
    if not (overlay / f"Modules/BuiltinDesktopPlugins/{comp}.qml").exists():
        sys.exit(f"rebrand: widget {comp}.qml missing from shell/overlay")
patch("Services/DesktopWidgetRegistry.qml", "    }\n\n    function registerLockBuiltins() {",
      reg + "\n    }\n\n    function registerLockBuiltins() {")
# The loader maps built-in types to components; anything else is treated as a plugin.
cases = "".join(f'        case "{wid}":\n            return {wid}Component;\n' for wid, *_ in WIDGETS)
comps = "".join(f'\n    property Component {wid}Component: Component {{\n        Archy47{wid.removeprefix("archy47")}Widget {{}}\n    }}\n'
                for wid, *_ in WIDGETS)
patch("Modules/Plugins/DesktopWidgetContent.qml",
      '        case "systemMonitor":\n            return systemMonitorComponent;\n',
      '        case "systemMonitor":\n            return systemMonitorComponent;\n' + cases)
patch("Modules/Plugins/DesktopWidgetContent.qml",
      "    property Component systemMonitorComponent: Component {\n        SystemMonitorWidget {}\n    }\n",
      "    property Component systemMonitorComponent: Component {\n        SystemMonitorWidget {}\n    }\n" + comps)
patch("Modules/DesktopWidgetLayer.qml",
      'inst.widgetType === "desktopClock" || inst.widgetType === "systemMonitor"',
      'inst.widgetType === "desktopClock" || inst.widgetType === "systemMonitor" || inst.widgetType.startsWith("archy47")',
      count=2)

# Archy47's own clock (Archy47ClockWidget) replaces upstream's on the desktop. Upstream's
# DClockWidget stays registered for the lock screen and greeter only, so it drops out of
# the desktop widget picker; existing desktop instances keep rendering.
patch("Services/DesktopWidgetRegistry.qml",
      '            component: "qs.Modules.BuiltinDesktopPlugins.DesktopClockWidget",\n',
      '            component: "qs.Modules.BuiltinDesktopPlugins.DesktopClockWidget",\n            lockOnly: true,\n')

# Shortcut hints and the spaces sidebar shown while the agent surface (Super + A) is open
# (shell/overlay/Modules/Archy47AgentHints.qml, Archy47AgentSpaces.qml).
patch("DMSShell.qml", "    DesktopWidgetLayer {}\n",
      "    DesktopWidgetLayer {}\n\n    Archy47AgentHints {}\n\n    Archy47AgentSpaces {}\n\n"
      "    Archy47EmptyWorkspaceHint {}\n")
# Desktop widgets belong to Home (the "desktop" workspace, config/hypr/user/workspaces.lua):
# elsewhere their surfaces unmap, so an empty workspace never passes for Home. The widget
# itself stays loaded (no reload, no refetch) because only shownHere changes.
patch("Modules/Plugins/DesktopPluginWrapper.qml", "    property bool widgetEnabled: true\n",
      "    property bool widgetEnabled: true\n    property bool shownHere: true\n")
patch("Modules/Plugins/DesktopPluginWrapper.qml",
      "readonly property bool contentShowing: widgetEnabled && content.activeComponent",
      "readonly property bool contentShowing: widgetEnabled && shownHere && content.activeComponent")
patch("Modules/DesktopWidgetLayer.qml", "import Quickshell\n", "import Quickshell\nimport Quickshell.Hyprland\n")
patch("Modules/DesktopWidgetLayer.qml", "                widgetEnabled: shouldBeVisible\n",
      "                widgetEnabled: shouldBeVisible\n"
      "                shownHere: !CompositorService.isHyprland\n"
      "                    || Hyprland.monitorFor(screenDelegate.screen)?.activeWorkspace?.name === \"desktop\"\n")

# Spotlight's built-in entries (Settings, Notepad, System Monitor, Color Picker, QR
# Generator, Power, VPN, Clipboard) say "dms" under their name and wear the DMS logo.
# They show as Archy47's, each with a plain icon for what it does.
patch("Services/AppSearchService.qml", 'comment: "dms",', 'comment: "Archy47",', count=8)
patch("Services/AppSearchService.qml", 'icon: "svg+corner:" + dmsLogoPath + "|', 'icon: "material:', count=5)

# Desktop at the far left of the workspaces (config/hypr/user/workspaces.lua): a Home
# button before the workspace pills (shell/overlay/Modules/DBar/Widgets/Archy47HomePill.qml),
# and the desktop's own workspace ("desktop") gets no pill of its own.
patch("Modules/DBar/Widgets/WorkspaceSwitcher.qml",
      "        Repeater {\n            id: workspaceRepeater\n",
      "        Archy47HomePill {\n            switcher: root\n        }\n\n"
      "        Repeater {\n            id: workspaceRepeater\n")
patch("Common/WorkspaceModel.js",
      "    const regular = raw.workspaces.filter(ws => !hyprlandSpecial(ws));\n",
      "    const regular = raw.workspaces.filter(ws => !hyprlandSpecial(ws) && ws.name !== \"desktop\");\n")

# Upstream's "What's New" window lists Dux Modular Shell's features under Archy47's
# version, and opened over the desktop at first login. Archy47's notes live in its README.
patch("Services/ChangelogService.qml", "readonly property bool changelogEnabled: true",
      "readonly property bool changelogEnabled: false")

print(f"rebrand: {len(set(done))} files patched")
