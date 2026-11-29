<p align="center"><img src="branding/logo/logo.svg" width="96" alt="Archy47 logo"></p>

<h1 align="center">Archy47</h1>
<p align="center"><b>The agentic Arch Linux.</b></p>
<p align="center">
  <a href="https://github.com/archylab/archy47/releases/latest"><img src="https://img.shields.io/github/v/release/archylab/archy47?label=release&color=e11d48" alt="Latest release"></a>
  <a href="https://github.com/archylab/archy47-iso/releases/latest"><img src="https://img.shields.io/github/v/release/archylab/archy47-iso?label=USB%20image&color=e11d48" alt="Latest USB image"></a>
  <a href="https://archy47.com"><img src="https://img.shields.io/badge/archy47.com-website-e11d48" alt="Website"></a>
</p>

<p align="center"><img src="docs/screenshots/desktop.png" alt="The Archy47 desktop: a flat black bar on the top edge, and clock, weather, calendar and agent-limit widgets over the black-and-red Archy47 wallpaper" width="860"></p>

Archy47 is Arch Linux built around AI agents. Your assistants live one key away on the
agent surface (Super+C), know where everything on the system is, and can change it for
you, with every root change behind a password prompt you approve. Around them: a quiet,
precise desktop (Hyprland and DankMaterialShell) in black and signal red.

It runs on any x86_64 machine and installs on top of plain Arch in about three minutes;
everything after that is normal Arch: official packages, `pacman -Syu`. Supported
laptops are recognised and get their drivers automatically (see [Hardware](#hardware)).

Archy47 is a fork of [Predarch](https://github.com/krnblds/predarch). The name and look
are a nod to a certain bald, barcoded professional; the artwork is original, drawn
from code in `branding/`.

```sh
curl -fsSL https://raw.githubusercontent.com/archylab/archy47/main/get.sh | sh
```

## The look

Black and signal red, like a dossier: solid near-black panels edged with one thin red
line, sharp 2 px corners on panels and windows alike, Inter type with JetBrains Mono for
the figures, a flat bar along the top edge, and quick motion with no shadows. Everything
follows one accent colour, so `archy47-theme ocean` turns every red line blue.

<p align="center"><img src="docs/screenshots/windows.png" alt="Two Ghostty terminals tiled by Hyprland: fastfetch and btop" width="860"></p>

<table>
  <tr>
    <td width="62%"><img src="docs/screenshots/launcher.png" alt="The app launcher open over the desktop"></td>
    <td width="38%"><img src="docs/screenshots/widgets.png" alt="Close-up of the clock, weather, calendar and agent-limit widgets"></td>
  </tr>
  <tr>
    <td>The launcher (Super+Space)</td>
    <td>Desktop widgets: clock, weather, calendar, agent limits; also battery, media, focus timer, notes and system info</td>
  </tr>
</table>

Prefer frosted glass with soft corners, pixel fonts, or the stock shell?
`archy47-style elegant`, `archy47-style pixel` or `archy47-style default`;
`archy47-style agent` brings this one back.

## Agentic

**archpilot** (Super+P) is an app for changing your setup by asking. Ask for something
("make the gaps smaller", "install VS Code and theme it to match", "night light after
sunset") and the assistant does it, checks it works, and shows what it changed, with a
diff viewer and one-click undo. It follows your desktop colours, and works from the
keyboard too: Ctrl+K for every action, Ctrl+D for a turn's diff, Ctrl+U to undo it.
`archpilot tui` is the same thing in a terminal.

- Choose **Claude Code**, **Codex**, **Grok** or **Antigravity**, each signed in with your own account.
- Assistants may change the whole system. Anything that needs root asks for your
  password first, in a dialog.
- Every turn is snapshotted (your dotfiles, `/etc` and the package list) and can be
  undone in one click, or with `archpilot undo` from any terminal if the desktop breaks.
- Prefer a fence? Switch archpilot to **Sandbox**: home folder only, no root.

The same CLIs work in any terminal (`claude`, `codex`, `grok`, `agy`), and Claude Code
and Codex are given Archy47's guide (`/usr/share/archy47/AGENTS.md`) so they know
where everything lives.

## What you get

| In the launcher | |
| --- | --- |
| **File Manager** | Fast, modern file browser with thumbnails |
| **Google Chrome** | Browser (the default; Firefox if Chrome can't be installed) |
| **Email** | Geary |
| **Ghostty** | Terminal |
| **Screenshot: Capture Area**, **Screenshot: Fullscreen** | To the clipboard and Pictures/Screenshots (also Print / Shift+Print) |
| **Screen Recording: Record Area**, **Record Fullscreen**, **Stop** | Video to Videos/Recordings, file copied to the clipboard (also Ctrl+Print / Ctrl+Shift+Print; press again to stop) |
| **Theme** | Recolour everything |
| **Update** | Update Archy47 and every package, in a terminal (`archy47-update`) |

Also: GitHub CLI, git set up with your name and email, PipeWire audio, Bluetooth,
NetworkManager, power profiles, zram swap. Steam, gamemode and MangoHud with `--gaming`.
DankMaterialShell already covers Wi-Fi, Bluetooth, audio and notifications, so there are no
extra applets.

## Themes

One choice recolours the whole desktop: bar and launcher, window borders, GTK and Qt
apps, the terminal and code editors. Open **Theme** from the launcher, pick a
wallpaper (Super+Y; each one is a theme), or:

```sh
archy47-theme              # menu
archy47-theme ocean        # crimson, ember, amber, forest, ocean, indigo, violet, rose, mono
archy47-theme '#3b82f6'    # any colour
archy47-theme wallpaper    # colours from your wallpaper
archy47-theme light        # or dark, toggle
```

<p align="center"><img src="docs/screenshots/themes.png" alt="The same desktop in four themes: crimson, ember, violet and ocean" width="860"></p>

40 wallpapers come with it: silk ribbons, dunes, pixel-art mountains and cities, and anime
scenes. Each one leads with a colour, so picking a theme picks a wallpaper to match.

## A quiet boot

No boot menu (hold Space, or Esc with GRUB, to see it), no scrolling text: the Archy47
splash, then the login screen. Works with systemd-boot and GRUB.

## Hardware

Archy47 isn't tied to any machine. The installer reads the model from the firmware (DMI)
and picks a hardware profile: a supported laptop gets its drivers and tuning, anything
else gets the generic profile (the full desktop and the right drivers for Intel, AMD and
NVIDIA graphics). `./install.sh --list-profiles` shows which one matches;
`--profile NAME` picks one by hand.

| Machine | Profile |
| --- | --- |
| Any PC or laptop | `generic` |
| Predator Triton 500 SE (PT516-51s) | `predator-triton-500se`, **tested** (support carried over from Predarch) |

The Predator profile adds fan control, thermal profiles and the Turbo key
([Linuwu-Sense](https://github.com/0x7375646F/Linuwu-Sense) driver, patched, built with DKMS),
CPU power limits that follow the power mode, and hybrid Intel + NVIDIA graphics with
`prime-run`.

## Install

**From a USB stick (no internet needed):** get
[Archy47 USB Maker](https://github.com/archylab/archy47-iso/blob/main/usb-maker/README.md)
for Windows, macOS or Linux, or download the image from the
[USB image releases](https://github.com/archylab/archy47-iso/releases/latest). Every
Archy47 release gets one, with every package on it. Start the computer from the stick
(UEFI), answer five questions, and it installs at the speed of the disk. Details in the
[image's README](https://github.com/archylab/archy47-iso#install).

**On top of an existing Arch install:**

1. Install Arch Linux ([guide](https://wiki.archlinux.org/title/Installation_guide), or
   `archinstall`) with a user that can use `sudo`.
2. Boot into it, connect to the internet, and run the command at the top of this page.
   Or by hand:

```sh
git clone https://github.com/archylab/archy47.git && cd archy47
./install.sh --dry-run   # every step it would take; changes nothing
./install.sh
```

It asks for your password and your git name and email, then runs unattended and shows one
line per stage. Everything the commands print goes to a log in `~/.cache/archy47/`.

Options: `--gaming`, `--no-ai`, `--no-archpilot`, `--profile NAME`, `--yes`, `--dry-run`.

To update later, run `archy47-update` (see [Updating](#updating)). Running the installer
again also works and resets Archy47's files to the current version. Files it replaces in
`~/.config` are backed up to `~/.config/archy47-backup/<date>/`, and system files to
`<file>.pre-archy47`.

**Moving to another disk:** running from a USB SSD and want Archy47 on the internal drive?

- `sudo tools/install-to-disk.sh /dev/nvme0n1` does a clean install there and carries your
  data over: keys, git and app logins, AI tool logins, projects, documents, Wi-Fi networks,
  same user and password. Archy47 installs itself on first login.
- `sudo tools/clone-to-disk.sh /dev/nvme0n1` copies the running system as it is instead.

Both erase the target disk and leave the running system untouched.

## Updating

```sh
archy47-update             # pull Archy47, upgrade the system (pacman -Syu), run new migrations
archy47-update --dry-run   # what it would do; changes nothing
```

Or open **Update** from the launcher (Super+Space): it runs the same command in a
terminal, which stays open until you press a key. **Settings → Software updates** shows
the version and commit this computer runs, whether Archy47 has moved on, and the same
Update button.

To stay in step without thinking about it, `archy47-update --auto on` (or *Update
automatically* in Settings) runs it every hour: it pulls Archy47, applies its fixes,
rebuilds the shell when that changed and follows new releases, and sends a
notification when something changed. Packages (`pacman -Syu`) stay your call.

Fixes reach existing installs as **migrations**: small scripts in `migrations/`, named
`<unix time>-<what>.sh`, that change only what's needed (one line of a config, say) and
keep your own edits. Each runs once, oldest first; done ones are recorded in
`~/.local/state/archy47/migrations/` (per user) and, for system-wide ones, in
`/var/lib/archy47/migrations/`. A new install marks every existing migration done, so
it starts from today. If one fails, the update stops there and it runs again next time.
Root steps ask for your password (sudo in a terminal, a password dialog otherwise);
`--no-upgrade` and `--no-pull` skip those steps.

Installed before `archy47-update` existed? Run it once from the repo, and it installs
itself: `git -C ~/.local/share/archy47 pull && ~/.local/share/archy47/system/usr/local/bin/archy47-update`.

**Writing a migration:** bring an old install to what `install.sh` sets up now, no
further. It is sourced with `set -Eeuo pipefail` and the installer's helpers (`run`,
`as_root`, `info`, `warn`); exit 0 when done or when there's nothing to do. It must be
safe to run twice, and on a machine that never needed it. Put `# scope: system` on a line
of its own for one that only changes files outside home. `tests/migrations.sh` runs them.

## Your accounts stay yours

Archy47 contains no credentials or personal data. Sign in to the AI tools and GitHub
with your own accounts after installing.

## Repository

```
install.sh, get.sh    the installer and the one-command bootstrap
lib/  steps/          shared helpers, one file per install stage
migrations/           fixes for existing installs, run by archy47-update
packages/             package lists (base, desktop, apps, per GPU vendor, gaming)
system/               files installed under / (session, greeter, helpers, the agent guide)
hardware/<profile>/   per laptop: profile.conf, install.sh, packages.txt, files/
config/               ~/.config files: hypr, ghostty, fastfetch
archpilot/            the AI setup assistant
branding/             logo, wallpapers, boot splash, os-release
shell/                Archy47 Shell: the rebranded DMS UI, its widgets (overlay/) and build
docs/screenshots/     the pictures in this README
tools/                install-to-disk.sh, clone-to-disk.sh, test-vm.sh
```

## Contributing

```sh
sudo pacman -S gitleaks shellcheck qemu-desktop edk2-ovmf
git config core.hooksPath .githooks   # blocks commits that contain secrets
tools/test-vm.sh install              # fresh Arch VM, runs the installer in it
tools/test-vm.sh gui                  # look at the result (login: archy47 / archy47)
```

**Releasing:** installs follow `main`; a release names a point on it. Bump `VERSION`
(0.1.0 → 0.1.1 for fixes, 0.2.0 for new features), commit, then tag it with the release
notes as the message and push both:

```sh
git tag -a v0.1.1 -m "Archy47 0.1.1" -m "What changed, in a few lines."
git push origin main v0.1.1
```

The Release workflow checks the tag matches `VERSION`, runs the tests and publishes the
GitHub release from the tag message. `archy47-update` shows the version and commit
(`v0.1.1 (1a2b3c4)`) and updates `/etc/os-release` when the version changes.

**Adding a laptop:** copy `hardware/predator-triton-500se` to `hardware/<model>`, set `NAME`,
`MODELS` (from `/sys/class/dmi/id/product_name`) and `STATUS=wip` in `profile.conf`, change
what the laptop needs, test it, and open a pull request.

CI runs shellcheck, gitleaks over the whole history, and an installer dry run in an Arch
container on every push.

## Licence

MIT (see `LICENSE`). `hardware/predator-triton-500se/linuwu-sense.patch` is GPL-3.0, like
the Linuwu-Sense driver. Archy47 builds on Arch Linux, Hyprland and DankMaterialShell,
which are separate projects, and isn't affiliated with any laptop maker. Product names are
used only to say which hardware has been tested. Archy47 isn't affiliated with or endorsed
by IO Interactive or the Hitman series.
