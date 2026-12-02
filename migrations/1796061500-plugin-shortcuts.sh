# shellcheck shell=bash
# Plugin shortcuts: archelon-plugin writes them to ~/.config/hypr/user/plugins.lua, and
# hyprland.lua now loads that file (optional: no plugins, no file). This adds the line
# to installs with the old hyprland.lua, after user.binds, keeping everything else.

conf=${XDG_CONFIG_HOME:-$HOME/.config}/hypr
main=$conf/hyprland.lua

# No Archelon Hyprland config, or a link into a repo checkout (it gets the change from git).
[[ -f $main && ! -L $main ]] || exit 0
grep -q 'user\.plugins' "$main" && exit 0
grep -q '^load("user.binds")' "$main" || { warn "hyprland.lua: no load(\"user.binds\") line; add load(\"user.plugins\", true) yourself"; exit 0; }

hypr_ok() {
  [[ -x $conf/check.sh ]] && has_cmd Hyprland || return 2
  "$conf/check.sh" "$@" >>"$LOG" 2>&1
}
before=0
hypr_ok || before=$?

backup="$HOME/.config/archelon-backup/$(date +%Y%m%d-%H%M%S)/hypr"
mkdir -p "$backup"
cp -a "$main" "$backup/hyprland.lua"
sed -i 's|^load("user.binds")$|load("user.binds")\nload("user.plugins", true)   -- plugin shortcuts, written by archelon-plugin|' "$main"
info "hyprland.lua: loads plugin shortcuts (old copy in ${backup/#$HOME/\~})"

if ((before == 0)); then
  if ! hypr_ok --reload; then
    cp -a "$backup/hyprland.lua" "$main"
    hypr_ok --reload || true
    warn "Hyprland rejected the new hyprland.lua; put the old one back. See: $conf/check.sh"
    exit 1
  fi
  info "Hyprland config valid${HYPRLAND_INSTANCE_SIGNATURE:+, reloaded}"
elif ((before == 1)); then
  warn "Hyprland config already had errors before this change; run $conf/check.sh"
fi
