# shellcheck shell=bash
# scope: system
# The launcher's "Theme" entry runs archelon-theme with nothing to set, which looked for a
# menu program (fuzzel, wofi, rofi) that Archelon doesn't install: it did nothing. It now
# opens Beacon on the themes. This brings that archelon-theme.

bin=${ARCHELON_BIN:-/usr/local/bin}
[[ -L $bin/archelon-theme ]] || install_root_file system/usr/local/bin/archelon-theme "$bin/archelon-theme" 755
info "themes: the launcher's Theme entry opens Beacon's list of themes"
