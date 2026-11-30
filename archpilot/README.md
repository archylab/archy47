# archpilot

A terminal app for changing your Arch + Hyprland + DankMaterialShell setup with
**Claude Code, Codex, Grok or Antigravity**. You can switch between them, keep several
chats, and come back to any chat later. Nothing they do is permanent.

Open it with **Super+P** (also Super+Shift+A), from the app launcher ("archpilot"), or by
running `archpilot`: it opens in its own Ghostty window. `archpilot tui` runs it in the
terminal you're in. Prefer the old browser window? Set `"open_with": "app"` in
`~/.config/archpilot/config.json`.

| Key | |
|---|---|
| Enter / Alt+Enter | Send / new line (↑ in an empty prompt brings back your last message) |
| `/` in the prompt | Commands: `/new` `/diff` `/undo` `/agent` `/access` `/steps` `/login` `/delete` `/help` (Tab completes) |
| Ctrl+P / F1 | Command palette / every key on one page |
| Ctrl+N | New chat (Alt+1…4 picks a suggestion on the start page) |
| Alt+↑ / Alt+↓ / Ctrl+F | Previous / next chat / find a chat |
| Ctrl+O | Pick the assistant (Claude Code, Codex, Grok, Antigravity) |
| Ctrl+D / Ctrl+U | Diff / undo the last turn that changed something (every turn's card also has its own *view diff* and *undo*) |
| Ctrl+X | Stop the running turn |
| Ctrl+S | Switch between system access and the home-only sandbox |
| Ctrl+E | Show every step an assistant took (or click a turn's step line) |
| Ctrl+B | Hide or show the chat list |
| PgUp / PgDn / End | Scroll the chat; End jumps back to the newest output and follows it |
| Ctrl+L | Sign in to the assistant (opens a terminal) |
| Ctrl+Q | Quit (the server keeps running) |

The mouse works too: click a chat, a suggestion, the assistant or access label in the top
bar, or the keys in the bottom bar.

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
- `open_with`: `"app"` (chrome-less Firefox window, app_id `archpilot`), `"xdg-open"`,
  or any command containing `{url}`.

The server listens on 127.0.0.1:47800 only, and needs a per-start secret token
(the `archpilot` command passes it), so other local users or websites can't drive it.
`archpilot stop` stops the server.
