# shellcheck shell=bash
# ~/Developer gets a folder icon with a wrench in Files, like Music and Downloads
# (system/usr/local/lib/archelon/developer-folder; archelon-session runs it at login from
# now on). This does it once now. User files only, no root.

"$ARCHELON_ROOT/system/usr/local/lib/archelon/developer-folder" || exit 1
[[ -d $HOME/Developer ]] && info "Files: ~/Developer has a wrench icon (restart Files to see it)"
true
