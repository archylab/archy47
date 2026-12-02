#!/bin/bash
# Archelon Shell's theme worker (what `dms matugen queue` used to do): renders the shell's
# matugen templates (shell/src/matugen) for the apps that are installed, after Theme.qml has
# worked out the palette (matugen dry run + the dank16 terminal palette, passed in as
# --import-json-string).
#
#   matugen-worker.sh generate [options] -- MATUGEN_ARGS...
#     --state-dir DIR      where dms-colors.json (the shell's own colours) goes
#     --shell-dir DIR      the shell (its matugen/configs and matugen/templates)
#     --config-dir DIR     ~/.config
#     --skip a,b,...       template ids not to render (gtk, ghostty, qt6ct, ...)
#     --terminals-always-dark, --terminal-opacity N (1..99), --no-user-templates,
#     --sync-portal MODE   also set org.gnome.desktop.interface color-scheme for MODE
#     --accent NAME        GNOME accent-color to set when the GTK colours are in use
#     --icon-theme NAME    for qtengine's config
#   Exit 0: colours changed; 2: nothing changed; anything else: failed.
#
#   matugen-worker.sh dryrun CONFIG_DIR USER_TEMPLATES(0|1) -- MATUGEN_ARGS...  (see below)
#
#   matugen-worker.sh qtengine CONFIG_DIR [ICON_THEME]
#     Point qtengine's config at the DankMatugen colour scheme (and icon theme).
set -u

qtengine_sync() {
	local config_dir=$1 icon=${2:-}
	local scheme=${XDG_DATA_HOME:-$HOME/.local/share}/color-schemes/DankMatugen.colors
	python3 - "$config_dir/qtengine/config.json" "$scheme" "$icon" <<'EOF'
import json, os, sys, tempfile
path, scheme, icon = sys.argv[1:4]
cfg = {}
try:
    with open(path) as f:
        text = f.read()
    if text.strip():
        cfg = json.loads(text) or {}
except FileNotFoundError:
    pass
theme = cfg.get("theme") or {}
if not isinstance(theme, dict):
    sys.exit("refusing to overwrite %s: theme is not an object" % path)
if os.path.exists(scheme):
    theme["colorScheme"] = scheme
if icon and icon != "System Default":
    theme["iconTheme"] = icon
cfg["theme"] = theme
os.makedirs(os.path.dirname(path), exist_ok=True)
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix="config-", suffix=".json.tmp")
with os.fdopen(fd, "w") as f:
    json.dump(cfg, f, indent=2)
    f.write("\n")
os.chmod(tmp, 0o644)
os.replace(tmp, path)
EOF
}

if [ "${1:-}" = qtengine ]; then
	qtengine_sync "${2:?config dir}" "${3:-}"
	exit
fi
# matugen-worker.sh dryrun CONFIG_DIR USER_TEMPLATES(0|1) -- MATUGEN_ARGS...
#   The palette matugen would make, as JSON (its pre-4.0 layout), writing nothing. Gets a
#   config of its own: without -c matugen reads (and may choke on) the user's.
if [ "${1:-}" = dryrun ]; then
	cfg=$(mktemp "${TMPDIR:-/tmp}/archelon-matugen-dry.XXXXXX") || exit 1
	trap 'rm -f "$cfg"' EXIT
	if [ "${3:-0}" = 1 ] && [ -f "$2/matugen/config.toml" ]; then
		awk '/^\[config\]/{on=1} on && /^\[templates/{exit} on' "$2/matugen/config.toml"
	else
		echo "[config]"
	fi >"$cfg"
	echo "[templates]" >>"$cfg"
	shift 3
	[ "${1:-}" = -- ] && shift
	# Some builds print a warning ahead of the JSON, which always opens with a lone "{".
	matugen "$@" -c "$cfg" --json hex --dry-run --old-json-output | sed -n '/^{$/,$p'
	exit "${PIPESTATUS[0]}"
fi
[ "${1:-}" = generate ] || { echo "usage: $0 generate [options] -- MATUGEN_ARGS... | dryrun CONFIG_DIR 0|1 -- MATUGEN_ARGS... | qtengine CONFIG_DIR [ICON_THEME]" >&2; exit 64; }
shift

state='' shell='' config='' skip='' always_dark=0 opacity=100 user_templates=1 portal_mode='' accent='' icon_theme=''
while [ $# -gt 0 ]; do
	case $1 in
	--state-dir) state=$2; shift 2 ;;
	--shell-dir) shell=$2; shift 2 ;;
	--config-dir) config=$2; shift 2 ;;
	--skip) skip=,$2,; shift 2 ;;
	--terminals-always-dark) always_dark=1; shift ;;
	--terminal-opacity) opacity=$2; shift 2 ;;
	--no-user-templates) user_templates=0; shift ;;
	--sync-portal) portal_mode=$2; shift 2 ;;
	--accent) accent=$2; shift 2 ;;
	--icon-theme) icon_theme=$2; shift 2 ;;
	--) shift; break ;;
	*) echo "matugen-worker: unknown option $1" >&2; exit 64 ;;
	esac
done
[ -n "$state" ] && [ -n "$shell" ] && [ -n "$config" ] && [ $# -gt 0 ] || { echo "matugen-worker: missing arguments" >&2; exit 64; }
command -v matugen >/dev/null || { echo "matugen is not installed" >&2; exit 127; }

config_home=${XDG_CONFIG_HOME:-$HOME/.config}
data_home=${XDG_DATA_HOME:-$HOME/.local/share}
cache_home=${XDG_CACHE_HOME:-$HOME/.cache}
emacs_dir=
for d in "$config_home/emacs" "$HOME/.emacs.d"; do [ -d "$d" ] && { emacs_dir=$d; break; }; done

mkdir -p "$state" || exit 1
exec 9>"$state/matugen.lock"
flock -w 45 9 || { echo "timed out waiting for another theme run" >&2; exit 1; }

tmp=$(mktemp -d "${TMPDIR:-/tmp}/archelon-matugen.XXXXXX") || exit 1
colors_out=$state/dms-colors.json
staging=$colors_out.tmp
trap 'rm -rf "$tmp"; rm -f "$staging"' EXIT

skipped() { case $skip in *,"$1",*) return 0 ;; esac; return 1; }
have() { local c; for c in "$@"; do command -v "$c" >/dev/null 2>&1 && return 0; done; return 1; }
flatpaks=
have flatpak && flatpaks=$(flatpak list --app --columns=application 2>/dev/null)
have_flatpak() { local a; for a in "$@"; do printf '%s\n' "$flatpaks" | grep -qxF "$a" && return 0; done; return 1; }
have_dir() { local d; for d in "$@"; do [ -d "$config_home/$d" ] && return 0; done; return 1; }

subst() {
	local s=$1
	s=${s//"'SHELL_DIR/"/"'$shell/"}
	s=${s//"'CONFIG_DIR/"/"'$config_home/"}
	s=${s//"'DATA_DIR/"/"'$data_home/"}
	s=${s//"'CACHE_DIR/"/"'$cache_home/"}
	s=${s//"'FLATPAK_CONFIG_DIR/"/"'$HOME/.var/app/"}
	[ -n "$emacs_dir" ] && s=${s//"'EMACS_DIR/"/"'$emacs_dir/"}
	printf '%s\n' "$s"
}
section() { # FILE: the config section of the user's matugen config, or "[config]"
	local user=$config/matugen/config.toml
	if [ "$user_templates" = 1 ] && [ -f "$user" ]; then
		awk '/^\[config\]/{on=1} on && /^\[templates/{exit} on' "$user"
	else
		echo "[config]"
	fi
}

# The shell's own colours: dms-colors.json from templates/dank.json.
{
	section
	echo
	grep -vx '\[config\]' "$shell/matugen/configs/base.toml" | while IFS= read -r line; do subst "$line"; done
	echo
} >"$tmp/head.toml"
dank() { printf "[templates.dank]\ninput_path = '%s/matugen/templates/dank.json'\noutput_path = '%s'\n\n" "$shell" "$1"; }
{ cat "$tmp/head.toml"; dank "$staging"; } >"$tmp/colors.toml"

run() { matugen --continue-on-error "$@"; }
run "$@" -c "$tmp/colors.toml" || exit 1
[ -s "$staging" ] || { echo "matugen did not write the colours" >&2; exit 1; }
changed=1
if [ -s "$colors_out" ] && [ "$(cat "$staging")" = "$(cat "$colors_out")" ]; then
	changed=0
	rm -f "$staging"
else
	mv -f "$staging" "$colors_out" || exit 1
fi

# Every installed app's template.
append() { # CONFIG_FILE [flatpak config path]
	local f=$shell/matugen/configs/$1 content
	[ -f "$f" ] || return
	content=$(cat "$f")
	if [ -n "${2:-}" ]; then
		content=${content//"'CONFIG_DIR/"/"'FLATPAK_CONFIG_DIR/$2/"}
		content=$(printf '%s\n' "$content" | sed -E 's/^\[templates\.(.*)\]$/[templates.\1-flatpak]/')
	fi
	subst "$content"
}
append_terminal() { # CONFIG_FILE
	local f=$shell/matugen/configs/$1 content name orig v
	[ -f "$f" ] || return
	content=$(cat "$f")
	if [ "$always_dark" = 1 ] || { [ "$opacity" -ge 1 ] && [ "$opacity" -le 99 ]; }; then
		for name in $(grep -o "'SHELL_DIR/matugen/templates/[^']*'" "$f" | sed "s|'SHELL_DIR/matugen/templates/||; s|'\$||"); do
			orig=$shell/matugen/templates/$name
			[ -f "$orig" ] || continue
			if [ "$always_dark" = 1 ]; then sed 's/\.default\./.dark./g' "$orig"; else cat "$orig"; fi >"$tmp/$name"
			if [ "$opacity" -ge 1 ] && [ "$opacity" -le 99 ]; then
				v=$(awk -v o="$opacity" 'BEGIN { printf "%g", o / 100 }')
				[ -n "$(tail -c1 "$tmp/$name")" ] && echo >>"$tmp/$name"
				case $name in
				kitty.conf) printf 'background_opacity %s\ndynamic_background_opacity yes\n' "$v" ;;
				foot.ini) printf 'alpha=%s\n' "$v" ;;
				ghostty.conf) printf 'background-opacity = %s\n' "$v" ;;
				alacritty.toml) printf '[window]\nopacity = %s\n' "$v" ;;
				esac >>"$tmp/$name"
			fi
			content=${content//"'SHELL_DIR/matugen/templates/$name'"/"'$tmp/$name'"}
		done
	fi
	subst "$content"
}
{
	cat "$tmp/head.toml"
	dank "$tmp/colors-again.json"
	skipped gtk || append gtk.toml
	skipped niri || ! have niri || append niri.toml
	skipped hyprland || ! have Hyprland || append hyprland.toml
	skipped mangowc || [ -z "${MANGO_INSTANCE_SIGNATURE:-}" ] || ! have mango || append mangowc.toml
	skipped qt5ct || ! have qt5ct || append qt5ct.toml
	skipped qt6ct || ! have qt6ct || append qt6ct.toml
	skipped fcitx5 || { { have fcitx5 || have_dir fcitx5; } && append fcitx5.toml; }
	skipped firefox || ! have firefox || append firefox.toml
	skipped pywalfox || ! have pywalfox || append pywalfox.toml
	skipped zenbrowser || { { have zen zen-browser zen-beta zen-twilight || have_flatpak app.zen_browser.zen; } && append zenbrowser.toml; }
	if ! skipped vesktop; then
		{ have vesktop || have_dir vesktop; } && append vesktop.toml
		have_flatpak dev.vencord.Vesktop && append vesktop.toml dev.vencord.Vesktop/config
	fi
	skipped vencord || { { have discord Discord discord-canary DiscordCanary || have_flatpak com.discordapp.Discord com.discordapp.DiscordCanary || have_dir Vencord; } && append vencord.toml; }
	skipped equibop || { { have equibop || have_dir equibop; } && append equibop.toml; }
	skipped ghostty || ! have ghostty || append_terminal ghostty.toml
	skipped kitty || ! have kitty || append_terminal kitty.toml
	skipped foot || ! have foot || append_terminal foot.toml
	skipped alacritty || ! have alacritty || append_terminal alacritty.toml
	skipped wezterm || ! have wezterm || append_terminal wezterm.toml
	skipped nvim || ! have nvim || append_terminal neovim.toml
	skipped dgop || ! have dgop || append dgop.toml
	skipped kcolorscheme || append kcolorscheme.toml
	if ! skipped vscode; then
		for dir in .vscode .var/app/com.visualstudio.code/data/vscode .vscode-oss .var/app/com.vscodium.codium/data/codium .cursor .windsurf .positron .antigravity-ide .vscode-insiders; do
			ext=$(compgen -G "$HOME/$dir/extensions/danklinux.dms-theme-*" | head -n1)
			[ -n "$ext" ] || continue
			id=$(printf '%s' "$dir" | tr -c 'a-zA-Z0-9' '-')
			for v in default dark light; do
				printf "[templates.dmsvscode%s%s]\ninput_path = '%s/matugen/templates/vscode-color-theme-%s.json'\noutput_path = '%s/themes/dankshell-%s.json'\n\n" "$id" "$v" "$shell" "$v" "$ext" "$v"
			done
		done
	fi
	skipped emacs || [ -z "$emacs_dir" ] || ! have emacs || append emacs.toml
	skipped zed || ! have zed zeditor zedit || append zed.toml
	if [ "$user_templates" = 1 ] && [ -f "$config/matugen/config.toml" ]; then
		awk '/^\[config\]/{on=0} /^\[templates/{on=1} on' "$config/matugen/config.toml"
		echo
	fi
	for f in "$config"/matugen/dms/configs/*.toml; do [ -f "$f" ] && { cat "$f"; echo; }; done
} >"$tmp/templates.toml"
run "$@" -c "$tmp/templates.toml" || exit 1

# Terminals reload their colours on a signal.
if ! skipped kitty && have kitty; then pkill -USR1 -x kitty; pkill -USR1 -x .kitty-wrapped; fi
if ! skipped ghostty && have ghostty; then pkill -USR2 -x ghostty; pkill -USR2 -x .ghostty-wrappe; fi

gset() { have gsettings && gsettings set "$@" 2>/dev/null; }
gget() { have gsettings && gsettings get "$@" 2>/dev/null | tr -d "'"; }
sync_scheme() {
	local want=prefer-dark cur
	[ "$portal_mode" = light ] && want=default
	cur=$(gget org.gnome.desktop.interface color-scheme)
	[ "$cur" = "$want" ] || { [ "$portal_mode" = light ] && [ "$cur" = prefer-light ]; } || gset org.gnome.desktop.interface color-scheme "$want"
}

if [ "$changed" = 1 ]; then
	if grep -qs dank-colors.css "$config/gtk-4.0/gtk.css" "$config/gtk-3.0/gtk.css"; then
		[ -n "$accent" ] && [ "$(gget org.gnome.desktop.interface accent-color)" != "$accent" ] && gset org.gnome.desktop.interface accent-color "$accent"
		[ -n "$portal_mode" ] && sync_scheme
		# GTK 4.22+ re-reads gtk.css imports when reduced-motion changes.
		cur=$(gget org.gnome.desktop.a11y.interface reduced-motion)
		if [ -n "$cur" ]; then
			if [ "$cur" = reduce ]; then gset org.gnome.desktop.a11y.interface reduced-motion no-preference; else gset org.gnome.desktop.a11y.interface reduced-motion reduce; fi
			sleep 0.1
			gset org.gnome.desktop.a11y.interface reduced-motion "$cur"
		fi
	fi
	if grep -A50 '^\[General\]' "$config/kdeglobals" 2>/dev/null | grep -q '^ColorScheme=DankMatugen' && have plasma-apply-colorscheme; then
		case $(sed -n 's/.*"mode": *"\([a-z]*\)".*/\1/p' "$colors_out" | head -n1) in
		light) plasma-apply-colorscheme DankMatugenLight ;;
		*) plasma-apply-colorscheme DankMatugenDark ;;
		esac >/dev/null 2>&1
	fi
	! skipped qt6ct && have qt6ct && [ -f "$config/qt6ct/qt6ct.conf" ] && touch "$config/qt6ct/qt6ct.conf"
	if ! skipped fcitx5 && have fcitx5 && have busctl; then
		busctl --user call org.fcitx.Fcitx5 /controller org.fcitx.Fcitx.Controller1 ReloadAddonConfig s classicui >/dev/null 2>&1
	fi
fi
if ! skipped qtengine && ! skipped kcolorscheme && { [ "${QT_QPA_PLATFORMTHEME:-}" = qtengine ] || [ "${QT_QPA_PLATFORMTHEME_QT6:-}" = qtengine ]; } && [ "$changed" = 1 ]; then
	qtengine_sync "$config" "$icon_theme" || echo "couldn't update qtengine's config" >&2
fi
[ -n "$portal_mode" ] && sync_scheme

[ "$changed" = 1 ] && exit 0
exit 2
