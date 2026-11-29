# shellcheck shell=bash
# System-wide setup: session launcher, greeter, zram, GPU, services.

# Back up a root-owned file once before Predarch replaces it.
backup_root_file() {
  local f=$1
  [[ -f $f && ! -f $f.pre-predarch ]] || return 0
  as_root cp -a "$f" "$f.pre-predarch"
  [[ $DRY_RUN = 1 ]] || info "backed up $f -> $f.pre-predarch"
}

write_gpu_rules() {
  local igpu=""
  ((${#INTEL_GPUS[@]})) && igpu=${INTEL_GPUS[0]}
  [[ -z $igpu ]] && ((${#AMD_GPUS[@]})) && igpu=${AMD_GPUS[0]}
  local dgpu=${NVIDIA_GPUS[0]:-}

  # Only hybrid machines need the links (see hypr-session).
  if [[ -z $igpu || -z $dgpu ]]; then
    as_root rm -f /etc/udev/rules.d/61-predarch-gpu.rules
    return 0
  fi
  info "Hybrid graphics: iGPU $igpu renders, NVIDIA $dgpu for its outputs and prime-run"
  write_root_file /etc/udev/rules.d/61-predarch-gpu.rules <<EOF
# Written by the Predarch installer from this machine's PCI addresses.
# Stable names for hypr-session, because card0/card1 can swap between boots.
KERNEL=="card*", KERNELS=="$igpu", SUBSYSTEM=="drm", SUBSYSTEMS=="pci", SYMLINK+="dri/predarch-igpu"
KERNEL=="card*", KERNELS=="$dgpu", SUBSYSTEM=="drm", SUBSYSTEMS=="pci", SYMLINK+="dri/predarch-dgpu"
EOF
  # Replaced by the file above (older Predator installer).
  as_root rm -f /etc/udev/rules.d/61-gpu-symlinks.rules
  as_root udevadm control --reload
  as_root udevadm trigger --subsystem-match=drm --action=change
}

enable_units() {
  local u
  for u in "$@"; do
    if systemctl list-unit-files "$u" >/dev/null 2>&1; then
      as_root systemctl enable "$u" >/dev/null 2>&1 || warn "could not enable $u"
    else
      warn "no unit $u, skipped"
    fi
  done
}

setup_display_manager() {
  local current
  current=$(readlink /etc/systemd/system/display-manager.service 2>/dev/null || true)
  current=${current##*/}
  if [[ -n $current && $current != greetd.service ]]; then
    warn "Another login manager is enabled: $current"
    if confirm "Switch to greetd (Predarch's login screen)?"; then
      as_root systemctl disable "$current"
    else
      info "Keeping $current. Pick the Hyprland session from it."
      return 0
    fi
  fi
  enable_units greetd.service
}

install_system() {
  step "System"
  install_root_file system/usr/local/bin/hypr-session /usr/local/bin/hypr-session 755
  backup_root_file /etc/greetd/config.toml
  install_root_file system/etc/greetd/config.toml /etc/greetd/config.toml
  # Unlock the gnome-keyring login keyring with the login password.
  backup_root_file /etc/pam.d/greetd
  install_root_file system/etc/pam.d/greetd /etc/pam.d/greetd
  install_root_file system/etc/systemd/zram-generator.conf /etc/systemd/zram-generator.conf

  # Desktop helpers and launcher entries.
  local f
  # Predarch Shell: DMS's UI, rebranded (shell/build.sh). If the build fails (offline,
  # upstream moved), predarch-shell falls back to DMS's built-in UI, so the desktop still works.
  if [[ $DRY_RUN = 1 ]]; then
    info "[dry-run] would build Predarch Shell into /usr/share/predarch/shell"
  else
    local shell_tmp
    shell_tmp=$(mktemp -d)
    if run "$PREDARCH_ROOT/shell/build.sh" "$shell_tmp/shell"; then
      as_root rm -rf /usr/share/predarch/shell
      as_root mkdir -p /usr/share/predarch
      as_root cp -r "$shell_tmp/shell" /usr/share/predarch/shell
      info "Predarch Shell built"
    else
      warn "couldn't build Predarch Shell (see the log); the shell will use DMS's own UI"
    fi
    rm -rf "$shell_tmp"
  fi
  for f in predarch-screenshot predarch-theme predarch-session predarch-shell predarch-style \
           predarch-agent predarch-agent-usage predarch-agent-statusline; do
    install_root_file "system/usr/local/bin/$f" "/usr/local/bin/$f" 755
  done
  for f in "$PREDARCH_ROOT"/system/usr/local/share/applications/*.desktop; do
    install_root_file "system/usr/local/share/applications/${f##*/}" "/usr/local/share/applications/${f##*/}"
  done
  for f in "$PREDARCH_ROOT"/branding/wallpapers/*.png; do
    install_root_file "branding/wallpapers/${f##*/}" "/usr/share/backgrounds/predarch/${f##*/}"
  done
  # Each wallpaper's accent colour, so predarch-theme can match wallpapers to themes.
  install_root_file branding/wallpapers/index.json /usr/share/backgrounds/predarch/index.json
  # Predarch's pixel-art app icons (branding/icons/make-icons.py), used by tidy-launcher.
  for f in "$PREDARCH_ROOT"/system/usr/share/icons/hicolor/scalable/apps/predarch-*.svg; do
    install_root_file "system/usr/share/icons/hicolor/scalable/apps/${f##*/}" \
      "/usr/share/icons/hicolor/scalable/apps/${f##*/}"
  done
  has_cmd gtk-update-icon-cache && as_root gtk-update-icon-cache -q -t -f /usr/share/icons/hicolor
  # The shell's service shows as "Predarch Shell".
  install_root_file system/etc/systemd/user/dms.service.d/predarch.conf /etc/systemd/user/dms.service.d/predarch.conf
  install_root_file system/usr/share/predarch/AGENTS.md /usr/share/predarch/AGENTS.md
  install_root_file system/usr/local/lib/predarch/tidy-launcher /usr/local/lib/predarch/tidy-launcher 755
  install_root_file system/etc/pacman.d/hooks/predarch-launcher.hook /etc/pacman.d/hooks/predarch-launcher.hook
  as_root /usr/local/lib/predarch/tidy-launcher

  if ((${#NVIDIA_GPUS[@]})); then
    install_root_file system/etc/modprobe.d/predarch-nvidia.conf /etc/modprobe.d/predarch-nvidia.conf
    install_root_file system/etc/systemd/system/nvidia-powerd.service.d/predarch-no-vm.conf \
      /etc/systemd/system/nvidia-powerd.service.d/predarch-no-vm.conf
    # Same settings from the older Predator installer.
    as_root rm -f /etc/modprobe.d/nvidia.conf /etc/modprobe.d/blacklist-nouveau.conf
  fi
  write_gpu_rules

  # Groups for brightness keys, input devices and audio.
  as_root usermod -aG video,input,audio "$USER"

  enable_units NetworkManager.service bluetooth.service power-profiles-daemon.service \
    thermald.service fstrim.timer systemd-timesyncd.service
  [[ $BOOTLOADER = systemd-boot ]] && enable_units systemd-boot-update.service
  ((${#NVIDIA_GPUS[@]})) && enable_units nvidia-suspend.service nvidia-hibernate.service \
    nvidia-resume.service nvidia-powerd.service
  if has_extra dev; then
    enable_units docker.socket
    as_root usermod -aG docker "$USER"
  fi
  # Every user's session gets the Secret Service (org.freedesktop.secrets).
  as_root systemctl --global enable gnome-keyring-daemon.socket >/dev/null 2>&1 \
    || warn "could not enable gnome-keyring-daemon.socket"
  setup_display_manager
  ok "login screen, services, wallpapers, launcher"
}
