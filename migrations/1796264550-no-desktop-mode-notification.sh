# shellcheck shell=bash
# Switching between the Classic and Keyboard desktop (Super + Shift + K, Super + L, the
# bar's desktop mode) no longer sends a notification, so nothing pops up and the Island
# stays as it is (user/classic.lua). Replaced only where it is still Archelon's own (the
# version before this change); one you edited is left as it is.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
classic=$conf/user/classic.lua
[[ -f $classic && ! -L $classic ]] || exit 0
grep -q 'notify-send' "$classic" || exit 0
[[ $(sha256sum "$classic" | cut -d' ' -f1) == c81d8fbed3ddd353568b31bacf639266417b752808751bcb79a8fd6855691121 ]] || exit 0
backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr/user"
mkdir -p "$backup"
cp -a "$classic" "$backup/"
install -m 644 "$ARCHELON_ROOT/config/hypr/user/classic.lua" "$classic"
