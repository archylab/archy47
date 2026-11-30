# archpilot

A terminal app for changing your Arch + Hyprland + DankMaterialShell setup with
**Claude Code, Codex, Grok or Antigravity**. You can switch between them, keep several
chats, and come back to any chat later. Nothing they do is permanent.

Open it with **Super+P** (also Super+Shift+A), from the app launcher ("archpilot"), or by
running `archpilot`: it opens in its own app window (Chrome's app mode, or a chrome-less
Firefox). It follows your desktop colours, light or dark, as `archy47-theme` changes them.
Prefer the terminal? `archpilot tui` runs the terminal app in the terminal you're in, and
`"open_with": "tui"` in `~/.config/archpilot/config.json` makes Super+P open that instead.

| Key | |
|---|---|
| Enter / Shift+Enter | Send / new line (↑ in an empty prompt brings back your last message) |
| `/` in the prompt | Commands: `/new` `/diff` `/undo` `/agent` `/access` `/steps` `/login` `/rename` `/delete` `/help` (Tab completes) |
| Ctrl+K | Command palette: every action, and every chat by name |
| Ctrl+/ or F1 | Every key on one page |
| Ctrl+Shift+O | New chat (Alt+1…4 picks a suggestion on the start page) |
| Alt+↑ / Alt+↓ / Ctrl+F | Previous / next chat / find a chat |
| Ctrl+O | Pick the assistant (Claude Code, Codex, Grok, Antigravity) |
| Ctrl+D / Ctrl+U | Diff / undo the last turn that changed something (every turn's card also has its own *View changes* and *Undo*) |
| Esc | Stop the running turn |
| Ctrl+S | Switch between system access and the home-only sandbox |
| Ctrl+E | Show every step an assistant took (or click a turn's step line) |
| Ctrl+B | Hide or show the chat list |

Replies stream in as the assistant works, with a live step list and timer. The diff
viewer shows each changed file with line numbers; each chat keeps its own unsent draft.

## Why it can't break your system

| Layer | What it does |
|---|---|
| Sandbox (bubblewrap) | Each assistant runs with `/` read-only and the *no-new-privileges* flag, so `sudo`, `pacman` and edits to `/etc`, `/usr` and `/boot` fail. Documents, Pictures, Downloads, Projects, `~/.ssh` and archpilot's own files are read-only too. Your dotfiles (`~/.config`, `~/.local`, `~/.bashrc` …) stay writable. |
| Snapshots | Before and after every turn, all tracked config files are committed to a private git repo (`~/.local/state/archpilot/snapshots.git`). |
| Undo | Each reply shows the files it changed, with **View changes** and **Undo**. Undo puts back only that turn's files, and skips any you've edited since. |
| Checks | After a turn touches `~/.config/hypr`, archpilot runs `hyprctl reload` and `hyprctl configerrors`, and shows any errors with **Ask to fix it** / **Undo** buttons. JSON files it changed are validated. |
| One turn at a time | Chats queue behind each other, so every snapshot and undo is exact. |

When something really needs root (a new package, a system service), the assistant
does the user-level part, then gives you a **"Run this yourself"** block (shown in
amber, with a Copy button) to run in your own terminal.

## If the desktop is broken

From any terminal or a TTY (Ctrl+Alt+F3):

```
archpilot history          # recent turns and the files they changed
archpilot undo             # undo the latest turn (or: archpilot undo <turn-id>)
archpilot diff <turn-id>   # what a turn changed
archpilot snapshots        # every snapshot
archpilot restore <snap>   # put all tracked files back to a snapshot
```

## First run

Each assistant needs one sign-in. Click **Sign in** next to it in the sidebar;
a terminal window opens where you log in, and you can close it afterwards.

## Configuration

Copy `~/.config/archpilot/config.example.json` to `~/.config/archpilot/config.json`
and keep only the keys you change. The main ones:

- `agents.<name>.new` / `resume`: the headless command line for each CLI
  (`{prompt}` and `{session}` are filled in). Change these if a CLI changes its flags.
- `read_only`: extra paths the assistants may not write.
- `track` / `ignore`: what gets snapshotted.
- `open_with`: `"app"` (the default: Chrome app window, or chrome-less Firefox),
  `"tui"` (the terminal app in its own Ghostty window), `"xdg-open"`, or any command
  containing `{url}`.

The server listens on 127.0.0.1:47800 only, and needs a per-start secret token
(the `archpilot` command passes it), so other local users or websites can't drive it.
`archpilot stop` stops the server.

## Working on the app

The web app is React + TypeScript (Vite, Tailwind, Radix-based components in the shadcn
style) in `web/`. Its build is committed in `ui/`, so installs and the offline USB image
need no Node:

```
cd archpilot/web
npm ci
npm run dev       # http://localhost:5173, talking to the running archpilot server
npm run build     # writes ../ui; commit it with the source
```

`tests/archpilot-web.py` runs a real server with a stand-in assistant and drives the
built app in headless Chrome. CI fails if `ui/` doesn't match `web/`. The server restarts
itself (keeping its token, so open windows carry on) once an update has replaced its
files and no turn is running.
