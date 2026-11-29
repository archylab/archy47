# shellcheck shell=bash
# scope: system
# An "Update" entry in the launcher (Super+Space) that runs archy47-update in a terminal.
# archy47-update installs itself to /usr/local/bin right after its migrations.

entry=system/usr/local/share/applications/archy47-update.desktop
dest=${ARCHY47_APPLICATIONS:-/usr/local/share/applications}/archy47-update.desktop

[[ -f $ARCHY47_ROOT/$entry ]] || exit 0
if [[ -f $dest && $(sha256sum < "$dest") = "$(sha256sum < "$ARCHY47_ROOT/$entry")" ]]; then
  exit 0
fi
install_root_file "$entry" "$dest" 644
info "launcher: Update (runs archy47-update in a terminal)"
