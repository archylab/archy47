# shellcheck shell=bash
# scope: system
# Screen recording and screenshots show on the bar, by the clock, instead of in
# notifications: a stop button with the time while recording, then "Recording saved" or
# "Screenshot copied" for a moment (a click opens it). The shell part comes with the update;
# this brings the archelon-record and archelon-screenshot that tell it. Also archelon-theme:
# picking an Archelon wallpaper brings its theme (for-wallpaper).

bin=${ARCHELON_BIN:-/usr/local/bin}
for f in archelon-record archelon-screenshot archelon-theme; do
  [[ -f $ARCHELON_ROOT/system/usr/local/bin/$f ]] || continue
  [[ -L $bin/$f ]] || install_root_file "system/usr/local/bin/$f" "$bin/$f" 755
done
info "capture: recording and screenshots show on the bar, by the clock"
