# shellcheck shell=bash
# scope: system
# Plugin widgets can name a mark (GitHub, GitLab, an agent's maker) and give each row its
# own small strip (0.10.10). The shell that draws them comes with the update; this brings
# the archelon-plugin that checks and passes them on, with the guide and the editor types.

[[ -f $ARCHELON_ROOT/system/usr/local/bin/archelon-plugin ]] || exit 0
install_plugin_system
info "plugins: widgets can show a mark and a strip per row"
