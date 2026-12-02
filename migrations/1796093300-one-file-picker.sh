# shellcheck shell=bash
# scope: system
# One file picker, Archelon's own, for every app: the desktop portal now asks the shell
# (portal-filechooser) instead of GTK, GTK and Qt apps ask the portal instead of opening
# their own dialogs, and scripts and plugins have archelon-file-picker. Apps pick it up
# after the next login.

bin=${ARCHELON_BIN:-/usr/local/bin}
# The updater loaded lib/common.sh before it moved to this release: what's new in lib/
# since then has to be loaded here.
# shellcheck source=lib/file-picker.sh
declare -F install_file_picker >/dev/null || source "$ARCHELON_ROOT/lib/file-picker.sh"
has_cmd pacman && { pacman -Q python-jeepney >/dev/null 2>&1 || as_root pacman -S --needed --noconfirm python-jeepney; }
install_file_picker
for f in hypr-session archelon-plugin; do
  [[ -L $bin/$f ]] || install_root_file "system/usr/local/bin/$f" "$bin/$f" 755
done
[[ -L /usr/local/lib/archelon/plugin-runtime.lua ]] || install_root_file system/usr/local/lib/archelon/plugin-runtime.lua /usr/local/lib/archelon/plugin-runtime.lua
for f in plugins-guide.md AGENTS.md plugin-types/archelon.lua; do
  [[ -L /usr/share/archelon/$f ]] || install_root_file "system/usr/share/archelon/$f" "/usr/share/archelon/$f"
done
info "Files: every app now opens Archelon's file picker (after your next login)"
