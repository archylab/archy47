# shellcheck shell=bash
# scope: system
# Saved logins unlock at login again on machines where a second keyring became the
# default (one created before Archelon unlocked the login keyring, or brought along in a
# restored home folder): apps saved to it, it stayed locked, and they asked to sign in
# every time. Installs the check (system/usr/local/lib/archelon/keyring-default) and the
# archelon-session that runs it at every login, which points the default back at "login".

for f in usr/local/lib/archelon/keyring-default usr/local/bin/archelon-session; do
  src=system/$f
  dest=${ARCHELON_PREFIX:-}/$f
  [[ -f $ARCHELON_ROOT/$src ]] || continue
  [[ -L $dest ]] && continue   # dev mode: a link into the repo is already up to date
  if [[ -f $dest && $(sha256sum < "$dest") = "$(sha256sum < "$ARCHELON_ROOT/$src")" ]]; then continue; fi
  install_root_file "$src" "$dest" 755
done
info "keyring: saved logins unlock at login (from your next login)"
