# shellcheck shell=bash
# scope: system
# A firewall, as new installs get: ufw with incoming blocked and outgoing allowed, on now
# and at every boot. A firewall that's already on (ufw active, or firewalld) is left alone.
# One root call: install ufw if needed, then turn it on.

if systemctl is-active -q firewalld 2>/dev/null; then
  info "firewalld is running; left as it is"
  exit 0
fi

# shellcheck disable=SC2016  # expanded by the root shell
ROOT_SH='set -eu
command -v ufw >/dev/null || pacman -S --needed --noconfirm ufw
if ufw status | grep -q "^Status: active"; then echo "ufw already on; your rules kept"; exit 0; fi
ufw default deny incoming
ufw default allow outgoing
ufw --force enable
systemctl enable --now ufw.service
echo "firewall on: incoming blocked, outgoing allowed"'

as_root bash -c "$ROOT_SH"
info "firewall: on (incoming blocked, outgoing allowed)"
