# shellcheck shell=bash
# scope: system
# The wallpapers carried over from Predarch (anime cities and landscapes, and the city,
# dunes, mountains and silk sets) are replaced by Archelon's own: the giant Cretaceous sea
# turtle the system is named after, one picture per theme colour, with new Grey and White
# themes beside Mono. This removes the old pictures, installs the new ones with their
# index, and brings the archelon-theme and the Beacon theme entries that know grey and
# white. A wallpaper that's gone is swapped for the one of the same colour.

dir=/usr/share/backgrounds/archelon
bin=${ARCHELON_BIN:-/usr/local/bin}
[[ -d $ARCHELON_ROOT/branding/wallpapers ]] || exit 0

# Links (distro-dev) follow the repo and are tidied by its sync; only copies are handled here.
old=()
for set in city dunes mountains silk; do
  for i in 01 02 03 04 05 06 07 08; do
    p=$dir/archelon-$set-$i.png
    [[ -f $p && ! -L $p ]] && old+=("$p")
  done
done
((${#old[@]})) && as_root rm -f "${old[@]}"
for f in "$ARCHELON_ROOT"/branding/wallpapers/*.png "$ARCHELON_ROOT"/branding/wallpapers/index.json; do
  [[ -L $dir/${f##*/} ]] || install_root_file "branding/wallpapers/${f##*/}" "$dir/${f##*/}"
done
[[ -L $bin/archelon-theme ]] || install_root_file system/usr/local/bin/archelon-theme "$bin/archelon-theme" 755
install_plugin_system

# The desktop was showing one of the removed sets: give it a new picture of the same colour.
if has_cmd archelon-shell; then
  cur=$(archelon-shell ipc call wallpaper get 2>/dev/null || true)
  if [[ $cur = "$dir"/* && ! -e $cur ]]; then
    case ${cur##*/} in
      archelon-city-*)      new=archelon-rose.png ;;
      archelon-dunes-*)     new=archelon-amber.png ;;
      archelon-mountains-*) new=archelon-violet.png ;;
      *)                    new=archelon-ocean.png ;;
    esac
    archelon-shell ipc call wallpaper set "$dir/$new" >/dev/null 2>&1 || true
  fi
fi
info "wallpapers: Archelon's own, one per theme colour; new Grey and White themes"
