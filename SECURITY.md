# Security

Please report security problems privately, not in a public issue:
[open a private report](https://github.com/getarchelon/archelon-linux/security/advisories/new)
on GitHub. Say what's affected (the installer, `archelon-update`, the USB image, a helper
in `/usr/local/bin`), how to reproduce it, and the version
(`grep VERSION= /etc/os-release`).

You'll get an answer within a few days. Fixes ship as a new release; installs pick them up
with `archelon-update`, through a migration where an existing install needs changing.

Supported: the newest release. Archelon follows Arch Linux, so package security fixes
come from Arch through `pacman -Syu` (which `archelon-update` runs).
