# shellcheck shell=bash
# scope: system
# Alt + Shift + 5 opens a capture toolbar, as on a Mac: a screenshot or a recording of the
# screen, a window or a selection. The shell part comes with the update; this brings the
# archelon-screenshot and archelon-record that take its "region", and the capture plugin's
# Beacon entry for it. The key itself: 1796165560-capture-toolbar-key.

bin=${ARCHELON_BIN:-/usr/local/bin}
for f in archelon-record archelon-screenshot; do
  [[ -L $bin/$f ]] || install_root_file "system/usr/local/bin/$f" "$bin/$f" 755
done
[[ -n ${ARCHELON_BIN:-} ]] || install_plugin_system
