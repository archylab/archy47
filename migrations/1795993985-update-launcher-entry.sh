# shellcheck shell=bash
# scope: system
# An "Update" entry in the launcher (Super+Space) that runs archelon-update in a terminal.
# archelon-update installs itself to /usr/local/bin right after its migrations.

entry=system/usr/local/share/applications/archelon-update.desktop
dest=${ARCHELON_APPLICATIONS:-/usr/local/share/applications}/archelon-update.desktop

[[ -f $ARCHELON_ROOT/$entry ]] || exit 0
if [[ -f $dest && $(sha256sum < "$dest") = "$(sha256sum < "$ARCHELON_ROOT/$entry")" ]]; then
  exit 0
fi
install_root_file "$entry" "$dest" 644
info "launcher: Update (runs archelon-update in a terminal)"
