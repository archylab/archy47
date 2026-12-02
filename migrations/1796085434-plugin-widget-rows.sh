# shellcheck shell=bash
# scope: system
# Plugin widgets can show steps and rows on their desktop card (0.10.8). The shell that
# draws them came with that update; this brings archelon-plugin, its Lua runtime, the
# plugin guide and the editor types, which check and pass them on. archelon-update
# restarts the shell afterwards (a new version rebuilds it), and with it archelon-plugin.

[[ -f $ARCHELON_ROOT/system/usr/local/bin/archelon-plugin ]] || exit 0
install_plugin_system
info "plugins: widgets can show steps and rows on their desktop card"
