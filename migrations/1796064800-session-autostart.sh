# shellcheck shell=bash
# scope: system
# Apps in ~/.config/autostart start at login again: archelon-session starts systemd's
# xdg-desktop-autostart.target, which a Hyprland session otherwise never reaches. And
# archelon-style records the look in use (~/.config/archelon/style) for Settings.

[[ -f $ARCHELON_ROOT/system/usr/local/bin/archelon-session ]] || exit 0
install_root_file system/usr/local/bin/archelon-session /usr/local/bin/archelon-session 755
install_root_file system/usr/local/bin/archelon-style /usr/local/bin/archelon-style 755
info "autostart: apps in ~/.config/autostart start at login (from the next login)"
