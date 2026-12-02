# shellcheck shell=bash
# scope: system
# Apps keep their own names and icons again; only the shell (DankMaterialShell, as
# Archelon Shell) and its helpers keep Archelon's. Runs the new launcher tidy-up (which
# removes the old overrides) and removes the pixel-art icons nothing uses any more.

src=system/usr/local/lib/archelon/tidy-launcher
dest=${ARCHELON_TIDY:-/usr/local/lib/archelon/tidy-launcher}
icons=${ARCHELON_ICONS:-/usr/share/icons/hicolor/scalable/apps}
[[ -f $ARCHELON_ROOT/$src ]] || exit 0
if [[ ! -L $dest ]]; then
  install_root_file "$src" "$dest" 755
fi
as_root "$dest"
gone=()
for n in files terminal email video images documents calculator; do
  [[ -e $icons/archelon-$n.svg || -L $icons/archelon-$n.svg ]] && gone+=("$icons/archelon-$n.svg")
done
if ((${#gone[@]})); then
  as_root rm -f "${gone[@]}"
  has_cmd gtk-update-icon-cache && as_root gtk-update-icon-cache -qtf "${icons%/scalable/apps}" || true
fi
info "launcher: apps keep their own names and icons"
