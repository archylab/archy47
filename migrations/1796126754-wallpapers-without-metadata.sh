# shellcheck shell=bash
# scope: system
# 0.10.23's wallpapers still carried what Midjourney writes into a PNG (the account
# name, the prompt and a job ID). The same pictures without it replace the copies here;
# links (distro-dev) already follow the repo.

dir=/usr/share/backgrounds/archelon
[[ -d $dir && -d $ARCHELON_ROOT/branding/wallpapers ]] || exit 0
for c in crimson ember amber forest ocean indigo violet rose mono grey white; do
  f=archelon-$c.png
  [[ -f $ARCHELON_ROOT/branding/wallpapers/$f && -f $dir/$f && ! -L $dir/$f ]] || continue
  cmp -s "$ARCHELON_ROOT/branding/wallpapers/$f" "$dir/$f" && continue
  install_root_file "branding/wallpapers/$f" "$dir/$f"
done
info "wallpapers: the pictures without their generator's metadata"
