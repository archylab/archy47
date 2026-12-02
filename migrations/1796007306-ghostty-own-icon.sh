# shellcheck shell=bash
# scope: system
# Ghostty has its own icon in the launcher again (it had Archelon's terminal icon). The
# launcher tidy-up rewrites its entry; run the new one. On a machine running from a
# checkout (tools/distro-dev) the installed script is a link to the repo already.

src=system/usr/local/lib/archelon/tidy-launcher
dest=${ARCHELON_TIDY:-/usr/local/lib/archelon/tidy-launcher}
[[ -f $ARCHELON_ROOT/$src ]] || exit 0
if [[ ! -L $dest ]]; then
  install_root_file "$src" "$dest" 755
fi
as_root "$dest"
info "launcher: Ghostty has its own icon"
