# Archelon Bar: the spec

Archelon Shell is replacing the forked DMS interface piece by piece with its own (Beacon
and Settings already are; this is the bar). The new bar is Archelon's own: one clear design,
few options, Hyprland only. The old bar (Modules/DBar) is gone.

## Look (Archelon's "Agent" style, the default)

- Nothing across the screen: each non-empty row floats in its own island, a pill
  (`Theme.surfaceContainer` at the bar's transparency, default 0.94, a 1 px border of the
  text colour at 8 %), 28 px tall, centred in the 36 px the bar reserves, 8 px from the edge.
- Icons only: a widget with icons shows nothing else (no labels, no figures: its popout
  has them), each icon in its own 30 px slot, widgets touching, so icons sit evenly apart.
  Widgets without an icon (clock, window title) show their words.
- Icons: Material Symbols (`Fonts.icons`), 17 px, `Theme.surfaceText`; `Theme.surfaceVariantText`
  for quiet things. Accent (`Theme.primary`) only for what's active; warning colours tint
  an icon (a busy CPU, an agent plan past 70 %).
- Hover: a round `Theme.surfaceText` at 6 % behind the icon. Pressed or its popout open:
  accent at 16 %.
- The Island (`archelonIsland`, IslandFace.qml) in the middle: the time and date, growing
  on a spring into the playing track (cover, title, a dancing equaliser) or, for a few
  seconds, a new notification.
- The default: the Island, and one row on the right: launcher, tray, clipboard, Agents, notifications,
  battery, control centre (network, Bluetooth, volume). Settings v44 moves existing bars
  there and drops the word and figure widgets.

## Configuration

Reads `SettingsData.barConfigs` (the same entries the Settings app edits):
`id, name, enabled, position` (Top or Bottom; Left/Right shown on top until vertical
bars exist), `screenPreferences` (["all"] or screen names), `showOnLastDisplay`,
`leftWidgets/centerWidgets/rightWidgets` (ids, or objects `{id, enabled, ...options}`),
`autoHide`, `transparency`, `fontScale`, `visible`. Anything else in a bar config is
ignored. Unknown widget ids are skipped quietly.

## Widgets

Each widget is a small QML file in Widgets/ with the same API (an `ArchelonBarWidget`
base: `barScreen`, `barConfig`, `section`, `options` (its entry), `ui`/theme, and helpers
to open a popout anchored under itself). Support at least the ids in the default lists
plus: network, vpn, bluetooth, volume status (if the old ids exist as separate widgets,
keep their ids), idleInhibitor, keyboardLayout, privacyIndicator, powerMenuButton,
systemUpdate, notepadButton, colorPicker, spacer/separator. Archelon plugins' widgets
(`plugin:<plugin>:<widget>`, a `[[widget]]` with where = "bar") are drawn by
Widgets/Plugin.qml from the data the plugin's Lua returns (Services/ArchelonPluginHost.qml). Keep each old id's meaning
so existing bar configs keep working. The Home pill (the old bar's ArchelonHomePill and how
its WorkspaceSwitcher showed it) keeps its behaviour.

## Popouts

The control centre, notification centre, battery, calendar/dashboard, VPN, system update,
clipboard history and tray menus stay the old ones for now (they are the next steps).
Open them through PopoutService exactly as the old widgets did, so they appear anchored
under the widget (DPopout.setTriggerPosition takes screen coordinates, the section, the
screen, the bar's position, thickness, spacing and config; BarWidgetService registers
widget items for popout anchoring: find what the popouts need and provide it). Escape
and clicking elsewhere close them as before.

## Everything else that relied on the old bar

Find and keep working: the exclusive zone (windows stay below the bar), auto-hide,
other surfaces that size themselves around the bar (Beacon, Archelon agent spaces,
the shortcut hints, desktop widgets, notifications' position), IPC (`archelon-shell ipc call bar ...`
toggles/reveal), multiple screens and screens coming and going.

## Settings

The Settings app's bar pages (schema.js section `desktop`, page `bar`, and
Custom/BarList.qml, Custom/BarWidgets.qml) must only offer what this bar supports: prune
rows and widget choices it ignores, keep the rest.

## Tests

- Pure logic (widget list parsing, which bars on which screen, defaults) in a `.pragma
  library` JS file with Node tests in tests/bar.mjs (like tests/settings.mjs), added to
  .github/workflows/ci.yml and release.yml.
- A preview: tests/bar-preview/ renders the bar view offscreen to PNGs with made-up data
  (see tests/settings-preview/ and its stubs for how), so the look can be checked without
  a session.
