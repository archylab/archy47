# Writing an Archelon plugin

For people and AI agents. Follow it exactly: `archelon-plugin check` rejects anything else.

## The shape

A plugin is a folder named after its id, with `plugin.toml` and, only if it needs logic,
`main.lua`. Your own plugins live in `~/.config/archelon/plugins/<id>/`.
`archelon-plugin new <id>` makes one to start from.

```toml
id = "focus"                    # lower-case letters, digits, -; 2-40; = the folder's name
name = "Focus timer"
version = "1.0.0"               # x.y.z; raise it for every release
description = "A 25-minute focus session, then a break."
archelon = ">=0.8"              # the Archelon versions it works with
author = "you"                  # optional; homepage = "https://..." too
permissions = ["notify", "timer"]

[[beacon]]                   # an entry in Beacon (any number of them)
title = "Start a focus session" # what people search for: say what it does
subtitle = "25 minutes"         # optional
keywords = ["pomodoro", "timer"]
icon = "timer"                  # a Material Symbols name
action = "start"                # see "Actions"
confirm = false                 # true: Enter twice (for anything destructive)

[[bind]]                        # a keyboard shortcut
keys = "SUPER + ALT + F"        # Hyprland's form: modifiers and a key joined by " + "
action = "start"
description = "Start a focus session"

[[hook]]                        # runs when something happens (see "Events")
event = "theme-set"
action = "on_theme"

[settings.minutes]              # typed settings: int, float, bool, string, choice
type = "int"
default = 25
min = 1
max = 120
label = "Focus minutes"
```

Unknown keys are errors, not ignored: no other keys exist. A plugin can also add widgets
(the bar, the desktop, the lock screen, control centre tiles), live Beacon results and
its own Settings page: see below.

## Actions

An action is one of:

- `"name"`: a global function in `main.lua`, called with `ctx` (`ctx.args`, `ctx.plugin`,
  `ctx.archelon`: the Archelon version running it, nil before 0.10.8).
- `{ run = ["program", "arg"] }`: starts a program (needs `"exec:program"`).
- `{ open = "https://..." }`: opens a link or file (needs `"open"`).
- `{ notify = "text" }`: shows a notification (needs `"notify"`).

Prefer these no-code forms; write `main.lua` only when there's real logic.

## Widgets: the bar, the desktop, the lock screen, the control centre

```toml
[[widget]]
id = "timer"                    # lower-case letters, digits, - and _
where = ["bar", "control-center"]   # any of "bar", "desktop", "lock", "control-center"
title = "Focus"                 # its name in pickers; the tile's and the card's title
icon = "timer"                  # Material Symbols; until update says otherwise
update = "widget"               # a function in main.lua returning what to show
every = 5                       # call it every 5 s (2 or more); optional
events = ["lock"]               # and when these happen (see "Events"); optional
click = "toggle"                # an action (any form, see "Actions"); optional
right_click = "status"          # optional (the bar; on the desktop a right click is the widget's own menu)
```

`update` returns a small table; every key is optional, and nothing else is allowed:

```lua
function widget(ctx)            -- ctx.widget = "timer"; ctx.event, ctx.args when an event woke it
  return {
    text = "12:34",             -- the bar's label, the tile's second line, the card's big text
    icon = "timer",
    value = 0.4,                -- a level 0..1 (a meter on the desktop card; "40%" if no text)
    on = true,                  -- the accent; a tile is shown switched on
    urgent = false,             -- the danger colour
    tooltip = "12:34 left",     -- the desktop card's caption
    title = "Focus",            -- instead of the manifest's title
    hidden = false,             -- true takes it off the bar and out of the control centre
    steps = { "ok", "busy", "idle" },   -- stages in order, a strip on the desktop card (up to 24)
    rows = {                    -- lines on the desktop card instead of the big text (up to 8)
      { text = "website", detail = "2 min ago", state = "ok", open = "https://...",
        steps = { "ok", "ok", "busy" } },   -- its own small strip, optional
    },
    mark = "github",            -- a company's mark before the title: "github", "gitlab",
                                -- "claude", "codex", "grok", "antigravity"
  }
end
```

`steps` and a row's `state` are each `"ok"`, `"busy"`, `"bad"` or `"idle"`: done, under way,
failed, not started. A row needs a `text`; `detail` is the quiet text on its right, `state`
gives it an icon (or name your own with `icon`), and `open` is a link a click on the row
opens (needs `"open"`). Rows and steps are for the desktop and lock-screen card; the bar
and the control centre show `text`, so always set that too: say the whole thing in one
line there (the worst row, the stage it's at). A card too short for its rows shows `text`
with the rows' states as its strip, or, when it is very short, the rows' names on one line
(keep a row's `text` short). Rows and steps came with Archelon 0.10.8, a row's
`steps` and `mark` with 0.10.10: a plugin that also runs on older ones checks `ctx.archelon`
(nil before 0.10.8) before returning them.

The shell draws it in Archelon's own look; plugins never ship QML. Where it shows up:
- **bar**: Settings › Desktop › Bar › Add lists it (bar configs name it `plugin:<plugin>:<id>`,
  like `plugin:focus:timer`, so it can go anywhere in any bar).
- **control-center**: a tile after the built-in ones; a click runs `click`.
- **desktop** / **lock**: Settings › Desktop widgets (or Lock screen) › Add. On the lock screen
  it only shows; clicks do nothing there.

`update` runs in a Lua that stays loaded, `click` and actions from Beacon or shortcuts
may run in a fresh one: keep state in `archelon.data`, not in Lua variables. After any
action of a plugin with widgets runs, its widgets update at once.

## Beacon results as you type

```toml
[[beacon_provider]]
id = "length"
name = "Focus timer"            # the heading over its results (default: the plugin's name)
icon = "timer"                  # for results without their own
prefix = "focus"                # optional: only "focus …" goes to it, without the word
search = "search"               # a function in main.lua
debounce = 200                  # ms to wait after the last key (0-2000, default 200)
```

```lua
function search(ctx)            -- ctx.query: what's typed (after the prefix)
  return {                      -- up to 20; each needs a title
    { title = "Focus for 10 minutes", subtitle = "Then a break", icon = "timer",
      action = "start_for", args = { "10" } },  -- action: a function in main.lua; gets ctx.args
    { title = "Copy the time", copy = "12:34" },  -- or copy: Enter copies this text
  }
end
```

With a prefix its results come first when the prefix is typed; without, after the usual
results for every query. Keep it quick: it runs as people type (10 s at most).

## A Settings page

Rows for your `[settings.<name>]`, shown in Settings › Beacon & Plugins › your plugin,
in order. Each `[[settings_page]]` is one row with exactly one of:

```toml
[[settings_page]]
group = "Sessions"              # a heading; the rows under it form a card

[[settings_page]]
slider = "minutes"              # an int or float setting; min/max default to the setting's
min = 5
max = 120
step = 5
unit = "min"                    # "%", "px", "ms", "s", "min"

[[settings_page]]
toggle = "indicator"            # a bool setting
label = "On-screen indicator"   # default: the setting's label
hint = "When a session starts"  # optional, any row

[[settings_page]]
choice = "sound"                # a choice setting
labels = ["A bell", "Silent"]   # optional, one per choice

[[settings_page]]
text = "greeting"               # a string setting
placeholder = "Hello"
when = "indicator"              # shown only if: "name", "!name", "name=value", "name!=value"

[[settings_page]]
action = "Start a session now"  # a button
run = "start"                   # an action (any form)
confirm = false                 # true: press twice
icon = "play_arrow"

[[settings_page]]
info = "A line of explanation."
```

Without a page, your settings show in the plugin's row in Settings' plugin list.
`archelon-plugin set <id> <name> <value>` changes one from a terminal.

## Events

For `[[hook]]` (runs an action) and a widget's `events` (updates it). `ctx.args` says more.

| Event | When | ctx.args |
|---|---|---|
| `login` | after you log in | |
| `post-update` | after archelon-update | |
| `theme-set` | the colours changed | the theme |
| `style-set` | the look changed | the style |
| `lock` / `unlock` | the screen locks / unlocks | |
| `idle` / `active` | away 5 minutes / back | |
| `resume` | woke from sleep | |
| `battery-low` | the battery runs low | the level |
| `power-changed` | charger in or out | `ac` or `battery` |
| `network-changed` | connected, dropped, changed | the status (`wifi`, `ethernet`, `disconnected`…) |
| `workspace-changed` | you switched workspace | its name |
| `notification` | a notification arrived (needs `"notifications"`) | its app, its summary |
| `wallpaper-set` | the wallpaper changed | the path |

## main.lua

Runs in a sandbox: no `io`, no `os.execute`/`getenv`/`remove`, no `require` (except
`require("archelon")`), no `load`/`dofile`. Everything outside goes through `archelon`:

| Call | Permission |
|---|---|
| `archelon.notify(title, body?)` | notify |
| `archelon.run({"prog", ...})` → `{exit, stdout, stderr}` | exec:prog |
| `archelon.spawn({"prog", ...})` (don't wait) | exec:prog |
| `archelon.open(url_or_path)` | open |
| `archelon.clipboard.set(text)` / `.get()` | clipboard |
| `archelon.later(seconds, "action")` | timer |
| `archelon.pick_file("action", options?)`: ask for a file (see "Asking for a file") | pick-file |
| `archelon.osd(icon, text, level?)`: an on-screen indicator, the words, or with a level (0..1) a bar like the volume's | osd |
| `archelon.http_get("https://host/...")` → `{status, body}` | net:host |
| `archelon.setting(name)` | (none) |
| `archelon.data.read(name)` / `.write(name, text)` (its own folder) | (none) |
| `archelon.log(...)`, `print(...)` (to `archelon-plugin log <id>`) | (none) |
| `archelon.json.encode(v)` / `.decode(s)` | (none) |

Types for editors: `/usr/share/archelon/plugin-types/archelon.lua` (`archelon-plugin new`
adds a `.luarc.json` pointing at it).

```lua
function start(ctx)
  local m = archelon.setting("minutes")
  archelon.notify("Focus", ("%d minutes, go."):format(m))
  archelon.later(m * 60, "done")
end

function done(ctx)
  archelon.notify("Focus", "Time for a break.")
end
```

## Asking for a file

Archelon has one file picker, its own, and it is the only one a plugin uses. Never open
another (zenity, kdialog, yad, a GTK or Qt file dialog, a browser's) and never build your
own list of files.

```lua
function choose(ctx)
  archelon.pick_file("chosen", { images = true, title = "Choose a picture" })
end

function chosen(ctx)              -- runs when they chose; not at all if they cancelled
  archelon.notify("Picked", ctx.args[1])
end
```

Options, all optional: `mode` (`"open"`, `"save"`, `"folder"`), `images = true` (pictures
only, shown as pictures), `filters = { "*.pdf", "*.epub" }`, `multiple = true`, `title`,
`name` (save: the suggested name), `path` (where it starts). `pick_file` returns at once:
a choice takes as long as the person takes, so the answer comes as a new run of `action`.

A program your plugin starts (a window, a script) asks the same picker with
`archelon-file-picker`, which prints the paths chosen, one per line (exit 1: cancelled;
`archelon-file-picker --help`). It needs `"exec:archelon-file-picker"` only if `main.lua`
itself runs it.

## Rules

- Ask for the fewest permissions that work. `"exec"` (any program) is shown to people as
  a warning; name programs instead (`"exec:git"`).
- One plugin, one purpose. Titles say what happens ("Copy my IP address").
- No secrets in the plugin. Anything personal goes in a setting.
- A file is asked for with Archelon's picker (`archelon.pick_file`, `archelon-file-picker`),
  nothing else.
- Don't fight the system: no editing files outside the plugin's data folder, no root.

## Checking, testing, publishing

1. `archelon-plugin check ~/.config/archelon/plugins/<id>`: until it says valid.
2. `archelon-plugin run <id> <action>` for each action; `archelon-plugin log <id>` shows
   what it printed and any error (a widget's or search's too). It's in Beacon already
   (search its title). Widgets and searches: try them with
   `echo '{"op":"refresh"}' | archelon-plugin serve` (it prints what each widget shows) and
   `echo '{"op":"query","text":"focus 10"}' | archelon-plugin serve`, then in the shell.
   A full example of everything: `/usr/share/archelon/plugins/focus`.
3. A `README.md`: what it does, its permissions, and how to install it:
   `archelon-plugin install https://github.com/<you>/archelon-plugin-<id>`.
4. `archelon-plugin publish <id>` puts it on GitHub as `archelon-plugin-<id>`, tagged
   `archelon-plugin` (it asks first). Publish only when the person has said yes.
