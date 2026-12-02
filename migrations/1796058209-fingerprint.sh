# shellcheck shell=bash
# scope: system
# Fingerprint unlock, as new installs have it: archelon-fingerprint (sudo, password
# dialogs, the lock screen; the password always works too), its lid check for PAM, the
# list of sensors it doesn't offer yet, and Fingerprint in the launcher. Nothing is
# turned on: a reader is offered once at login, and the setup is up to you.

[[ -f $ARCHELON_ROOT/system/usr/local/bin/archelon-fingerprint ]] || exit 0
install_root_file system/usr/local/bin/archelon-fingerprint /usr/local/bin/archelon-fingerprint 755
install_root_file system/usr/local/lib/archelon/fingerprint-skip /usr/local/lib/archelon/fingerprint-skip 755
install_root_file system/usr/share/archelon/fingerprint-unreliable /usr/share/archelon/fingerprint-unreliable
install_root_file system/usr/local/share/applications/archelon-fingerprint.desktop \
  /usr/local/share/applications/archelon-fingerprint.desktop
install_root_file system/usr/local/bin/archelon-session /usr/local/bin/archelon-session 755
info "fingerprint: archelon-fingerprint (Fingerprint in the launcher)"
