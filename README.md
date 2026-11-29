# Predarch

**Arch Linux, tuned for Acer Predator laptops.** Hyprland with a modular Lua config,
DankMaterialShell, an AI setup assistant, and the PredatorSense features
(fans, thermal profiles, Turbo key, RGB) working on Linux.

Predarch is an install layer on top of plain Arch: you install Arch the normal way,
run one script, and get the full desktop plus drivers and tuning for your laptop.
Packages come from the official Arch repos, and updates are normal `pacman -Syu`.

## Supported hardware

| Laptop | Model (DMI) | Status |
| --- | --- | --- |
| Acer Predator Triton 500 SE | `Predator PT516-51s` | **Tested** |
| More Predator models | | In the works |

Other machines get the **generic** profile: the full desktop and the right GPU
drivers (Intel, AMD, NVIDIA, hybrid), without the Predator-specific extras.
See which profile your machine matches:

```sh
./install.sh --list-profiles
```

On the Triton 500 SE, Predarch sets up:

- **linuwu_sense** ([Linuwu-Sense](https://github.com/0x7375646F/Linuwu-Sense), with a
  Predarch patch): fan control, RGB, thermal profiles; the Turbo key cycles profiles
  and its LED follows. Built with DKMS, so it survives kernel updates.
- **predator-power**: CPU power limits that follow the selected power mode (lower on
  battery), and full fans above 85 °C until the CPU is back under 70 °C.
- **Hybrid graphics**: Hyprland renders on the Intel iGPU (built-in panel, battery
  life) and also drives the RTX 3070's outputs (HDMI). `prime-run <app>` starts an
  app on the NVIDIA GPU. Video memory is kept across suspend.

## What you get

- **Hyprland** with a Lua config split into modules (`~/.config/hypr/user/*.lua`):
  keybinds, look, input, rules. `~/.config/hypr/check.sh` validates changes.
- **DankMaterialShell**: bar, launcher, notifications, lock screen, and colours
  generated from your wallpaper.
- **archpilot** (Super+A): chat with Claude Code, Codex or Grok to change your setup.
  Sandboxed (no root, personal folders read-only), and every turn can be undone.
- greetd login, PipeWire audio, zram swap, NetworkManager, Bluetooth, power profiles,
  and optionally Steam, gamemode and MangoHud.

Some keys: **Super+Space** launcher, **Super+Return** terminal,
**Super+1-0** workspaces, **Super+Shift+1-0** move a window there,
**three-finger swipe** to change workspace, **Super+Shift+/** every keybind.

## Install

1. Install Arch Linux ([guide](https://wiki.archlinux.org/title/Installation_guide), or
   `archinstall`) with a user that can use `sudo`. UEFI with systemd-boot is recommended.
2. Boot into it, connect to the internet, then:

```sh
git clone https://github.com/krnblds/predarch.git
cd predarch
./install.sh --dry-run   # see everything it would do; changes nothing
./install.sh
```

3. Reboot.

Options: `--no-gaming`, `--no-archpilot`, `--profile NAME`, `--yes`. See `./install.sh --help`.

The installer is safe to run again (to update, `git pull` then `./install.sh`). Files in
`~/.config` that it replaces are backed up to `~/.config/predarch-backup/<date>/`,
and system files to `<file>.pre-predarch`.

### Moving an install to another disk

Running Predarch from a USB SSD and want it on the internal drive?
`sudo tools/clone-to-disk.sh /dev/nvme0n1` copies the running system across and
makes it bootable. **It erases the target disk.** The running system isn't touched.

## Your accounts stay yours

Predarch contains no credentials and no personal data. After installing, set up
your own:

```sh
git config --global user.name  "Your Name"
git config --global user.email "you@example.com"
```

and sign in to the AI tools archpilot uses with your own accounts.

## Repository layout

```
install.sh            entry point; runs steps/ in order
lib/                  shared helpers, hardware detection
steps/                one file per install stage
packages/             package lists (base, desktop, per GPU vendor, gaming)
system/               files installed under / (session launcher, greeter, zram, NVIDIA)
hardware/<profile>/   per-laptop: profile.conf, install.sh, packages.txt, files/
config/               ~/.config files: hypr, kitty, fastfetch
archpilot/            the AI setup assistant
branding/             os-release, boot menu name, logo
tools/                clone-to-disk.sh
```

## Adding a laptop

1. Get the model name: `cat /sys/class/dmi/id/product_name`.
2. Copy `hardware/predator-triton-500se` to `hardware/<your-model>` and edit `profile.conf`:
   `NAME`, `MODELS` (the DMI name), and `STATUS=wip` until it's been tested.
3. Change `install.sh`, `packages.txt` and `files/` for what your laptop needs.
4. Run `./install.sh --dry-run` on the laptop, then the real install, and open a pull
   request listing what you tested.

## Contributing

Enable the secret scan once per clone, so a key or token can't be committed by accident:

```sh
sudo pacman -S gitleaks shellcheck
git config core.hooksPath .githooks
```

CI runs shellcheck, gitleaks over the whole history, and an installer dry run in an
Arch container on every push.

## Credits and licence

Predarch is MIT licensed (see `LICENSE`). `hardware/predator-triton-500se/linuwu-sense.patch`
is a patch to [Linuwu-Sense](https://github.com/0x7375646F/Linuwu-Sense) and is GPL-3.0,
like the driver. Predarch builds on Arch Linux, Hyprland and DankMaterialShell, which are
separate projects. Predarch isn't affiliated with Acer; Predator and PredatorSense are
Acer's trademarks.
