# shellcheck shell=bash
# Predator Triton 500 SE (PT516-51s): fan control, thermal profiles and the Turbo key.
#   * linuwu_sense driver (fans, RGB, thermal profiles, Turbo key), Archy47-patched, via DKMS
#   * predator-power: CPU power limits that follow the power mode, plus a fan boost when hot

LINUWU_REPO=https://github.com/0x7375646F/Linuwu-Sense.git
LINUWU_COMMIT=df84ac7a020efebd4cd1097e73940d93eb959093
LINUWU_VERSION=archy47-${LINUWU_COMMIT:0:7}

profile_dir() { echo "$ARCHY47_ROOT/hardware/predator-triton-500se"; }

# Build the patched source into a temp dir and print its path.
linuwu_build_source() {
  local tmp
  tmp=$(mktemp -d)
  if [[ -d $ARCHY47_ROOT/prebuilt/linuwu-sense/.git ]]; then
    git clone -q "$ARCHY47_ROOT/prebuilt/linuwu-sense" "$tmp/src" || die "could not copy linuwu-sense"
  else
    git clone -q "$LINUWU_REPO" "$tmp/src" || die "could not clone $LINUWU_REPO"
  fi
  git -C "$tmp/src" -c advice.detachedHead=false checkout -q "$LINUWU_COMMIT" \
    || die "upstream commit $LINUWU_COMMIT not found"
  git -C "$tmp/src" apply "$(profile_dir)/linuwu-sense.patch" \
    || die "linuwu-sense.patch no longer applies to $LINUWU_COMMIT"
  cat > "$tmp/src/dkms.conf" <<EOF
PACKAGE_NAME="linuwu-sense"
PACKAGE_VERSION="$LINUWU_VERSION"
BUILT_MODULE_NAME[0]="linuwu_sense"
BUILT_MODULE_LOCATION[0]="src"
DEST_MODULE_LOCATION[0]="/kernel/drivers/platform/x86"
MAKE[0]="make -C \${kernel_source_dir} M=\${dkms_tree}/\${PACKAGE_NAME}/\${PACKAGE_VERSION}/build modules"
CLEAN="make -C \${kernel_source_dir} M=\${dkms_tree}/\${PACKAGE_NAME}/\${PACKAGE_VERSION}/build clean"
AUTOINSTALL="yes"
EOF
  echo "$tmp/src"
}

install_linuwu_sense() {
  info "linuwu_sense driver ($LINUWU_VERSION)"
  if [[ $DRY_RUN = 1 ]]; then
    run git clone "$LINUWU_REPO" "&& checkout $LINUWU_COMMIT && apply linuwu-sense.patch"
    run sudo dkms install "linuwu-sense/$LINUWU_VERSION"
    return 0
  fi

  local src v installed
  src=$(linuwu_build_source)

  # Already installed from identical source (any DKMS version name)? Keep it.
  for v in /usr/src/linuwu-sense-*/; do
    [[ -f $v/src/linuwu_sense.c ]] || continue
    if cmp -s "$v/src/linuwu_sense.c" "$src/src/linuwu_sense.c"; then
      installed=${v%/}; installed=${installed##*/linuwu-sense-}
      if grep -q installed <<<"$(dkms status "linuwu-sense/$installed" 2>/dev/null)"; then
        info "linuwu_sense already installed from the same source (linuwu-sense/$installed)"
        rm -rf "${src%/src}"
        return 0
      fi
    fi
  done

  # A different build is installed: replace it, so two copies don't fight over the module.
  for v in $(dkms status linuwu-sense 2>/dev/null | sed -n 's|^linuwu-sense/\([^,:]*\).*|\1|p' | sort -u); do
    warn "replacing installed linuwu-sense/$v"
    as_root dkms remove "linuwu-sense/$v" --all
    as_root rm -rf "/usr/src/linuwu-sense-$v"
  done

  as_root cp -r "$src" "/usr/src/linuwu-sense-$LINUWU_VERSION"
  as_root dkms install "linuwu-sense/$LINUWU_VERSION"
  rm -rf "${src%/src}"
  info "linuwu_sense built for $(uname -r); DKMS rebuilds it on kernel updates"
}

profile_install() {
  local files
  files=$(profile_dir)/files

  install_linuwu_sense

  info "Module options, acer_wmi blacklist, load at boot"
  # Older names for the same settings (earlier Predator installer).
  as_root rm -f /etc/modprobe.d/blacklist-acer_wmi.conf /etc/modprobe.d/linuwu_sense.conf
  as_root install -Dm644 "$files/etc/modprobe.d/archy47-acer-wmi.conf"     /etc/modprobe.d/archy47-acer-wmi.conf
  as_root install -Dm644 "$files/etc/modprobe.d/archy47-linuwu-sense.conf" /etc/modprobe.d/archy47-linuwu-sense.conf
  as_root install -Dm644 "$files/etc/modules-load.d/linuwu_sense.conf"      /etc/modules-load.d/linuwu_sense.conf
  as_root install -Dm644 "$files/etc/systemd/system/linuwu_sense.service"   /etc/systemd/system/linuwu_sense.service

  info "predator-power (power limits per mode, fan boost above 85 °C)"
  as_root install -Dm755 "$files/usr/local/sbin/predator-power"             /usr/local/sbin/predator-power
  as_root install -Dm644 "$files/etc/systemd/system/predator-power.service" /etc/systemd/system/predator-power.service

  as_root systemctl daemon-reload
  as_root systemctl enable linuwu_sense.service predator-power.service

  if [[ ! -d /opt/damx ]]; then
    info "Optional: DAMX gives a graphical app for fans, RGB and power modes."
    info "RGB and power modes. Archy47 doesn't bundle it; its runtime libraries are installed."
  fi
  ok "fans, thermal profiles, Turbo key, power limits"
}
