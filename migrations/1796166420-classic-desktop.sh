# shellcheck shell=bash
# scope: system
# The Classic desktop (Super + Shift + K): archelon-titlebars, which builds the titlebar
# plugin for the installed Hyprland, and the agent guide that mentions it. The Hyprland
# side: 1796166421-classic-desktop-config.

bin=${ARCHELON_BIN:-/usr/local/bin}
[[ -L $bin/archelon-titlebars ]] || install_root_file system/usr/local/bin/archelon-titlebars "$bin/archelon-titlebars" 755
[[ -L /usr/share/archelon/AGENTS.md ]] || install_root_file system/usr/share/archelon/AGENTS.md /usr/share/archelon/AGENTS.md
