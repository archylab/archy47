# shellcheck shell=bash
# scope: system
# Archelon no longer tunes drivers or hardware itself: GPUs run as Arch packages them
# (nvidia-utils sets the NVIDIA module options and blacklists nouveau on its own), and
# Hyprland picks the GPUs. What earlier installs and updates put in place goes:
#   - Archelon's NVIDIA module options, runtime-power udev rule and nvidia-powerd drop-in
#   - the iGPU/dGPU links for hypr-session, and archelon-gpu's leftovers
#   - the hardware quirks' MT7925 Bluetooth drop-in and the low-memory zram sysctl
# Packages the quirks installed (thermald, asusctl, ...) stay. Restart afterwards.

bin=${ARCHELON_BIN:-/usr/local/bin}
lib=${ARCHELON_LIB:-/usr/local/lib/archelon}
etc=${ARCHELON_ETC:-/etc}

as_root rm -f "$bin/archelon-gpu" "$lib/nvidia-power" \
  "$etc/modprobe.d/archelon-nvidia.conf" "$etc/modprobe.d/archelon-nvidia-off.conf" \
  "$etc/udev/rules.d/61-archelon-gpu.rules" "$etc/udev/rules.d/62-archelon-nvidia-pm.rules" \
  "$etc/udev/rules.d/63-archelon-nvidia-off.rules" \
  "$etc/systemd/system/nvidia-powerd.service.d/archelon-no-vm.conf" \
  "$etc/systemd/system/bluetooth.service.d/archelon-mt7925.conf" \
  "$etc/sysctl.d/90-archelon-zram-eager.conf"
[[ -L $bin/hypr-session ]] || install_root_file system/usr/local/bin/hypr-session "$bin/hypr-session" 755
[[ -L /usr/share/archelon/AGENTS.md ]] || install_root_file system/usr/share/archelon/AGENTS.md /usr/share/archelon/AGENTS.md
if has_cmd udevadm; then as_root udevadm control --reload || true; fi
if has_cmd systemctl; then as_root systemctl daemon-reload || true; fi
