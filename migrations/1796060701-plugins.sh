# shellcheck shell=bash
# scope: system
# Plugins, as new installs have them: archelon-plugin and its Lua sandbox, the built-in
# plugins (themes and looks, screenshots and recording, power, quick links, a focus
# timer; Beacon's themes and power entries moved into them), the plugin guide, and
# Beacon › Plugins. The newer archelon-theme, -style, -screenshot and -session tell
# plugins what happened. archelon-update rebuilds Beacon's plugin index afterwards.

[[ -f $ARCHELON_ROOT/system/usr/local/bin/archelon-plugin ]] || exit 0
has_cmd lua || as_root pacman -S --needed --noconfirm lua
install_plugin_system
for f in archelon-theme archelon-style archelon-screenshot archelon-session; do
  install_root_file "system/usr/local/bin/$f" "/usr/local/bin/$f" 755
done
info "plugins: archelon-plugin, the built-in plugins, Beacon › Plugins"
