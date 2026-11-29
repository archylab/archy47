# shellcheck shell=bash
# Install packages: base + desktop + GPU drivers for what was detected + profile extras.

enable_multilib() {
  if grep -q '^\[multilib\]' /etc/pacman.conf; then return 0; fi
  info "Enabling the [multilib] repo (32-bit libraries for Steam and GPU drivers)"
  as_root sed -i '/^#\[multilib\]/,/^#Include/ s/^#//' /etc/pacman.conf
  [[ $DRY_RUN = 1 ]] && return 0
  grep -q '^\[multilib\]' /etc/pacman.conf \
    || die "couldn't enable [multilib] in /etc/pacman.conf; uncomment it by hand and re-run"
  # Sync the new repo now (as a full upgrade, never -Sy alone) so its packages can be found.
  as_root pacman -Syu --noconfirm
}

collect_packages() {
  PKGS=()
  local list
  for list in base desktop; do mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list "$list"); done
  ((${#INTEL_GPUS[@]}))  && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list gpu-intel)
  ((${#AMD_GPUS[@]}))    && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list gpu-amd)
  ((${#NVIDIA_GPUS[@]})) && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list gpu-nvidia)
  ((${#OTHER_GPUS[@]}))  && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list gpu-generic)
  [[ $WITH_AI = 1 ]] && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list apps)
  [[ $WITH_AI = 0 ]] && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list apps | grep -vx openai-codex)
  [[ $WITH_GAMING = 1 ]] && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list gaming)

  case $(grep -m1 '^vendor_id' /proc/cpuinfo | awk '{print $3}') in
    GenuineIntel) PKGS+=(intel-ucode) ;;
    AuthenticAMD) PKGS+=(amd-ucode) ;;
  esac

  local extra=$PREDARCH_ROOT/hardware/$PROFILE/packages.txt
  [[ -f $extra ]] && mapfile -t -O "${#PKGS[@]}" PKGS < <(sed -e 's/#.*//' -e 's/[[:space:]]\+$//' -e '/^$/d' "$extra")

  mapfile -t PKGS < <(printf '%s\n' "${PKGS[@]}" | awk '!seen[$0]++')
}

# Download several packages at once (Arch's default is 5).
tune_pacman() {
  if grep -qE '^ParallelDownloads *= *([1-9][0-9]+)' /etc/pacman.conf; then return 0; fi
  if grep -qE '^#? *ParallelDownloads' /etc/pacman.conf; then
    as_root sed -i -E 's/^#? *ParallelDownloads.*/ParallelDownloads = 10/' /etc/pacman.conf
  else
    as_root sed -i 's/^\[options\]/[options]\nParallelDownloads = 10/' /etc/pacman.conf
  fi
  info "pacman: 10 parallel downloads"
}

install_packages() {
  step "Packages"
  tune_pacman
  collect_packages
  [[ " ${PKGS[*]} " == *" lib32-"* ]] && enable_multilib

  # Drop names the repos don't have, with a warning, rather than failing the whole install.
  local available missing=() keep=() p
  available=$(pacman -Slq 2>/dev/null | sort -u)
  for p in "${PKGS[@]}"; do
    if grep -qxF "$p" <<<"$available"; then keep+=("$p"); else missing+=("$p"); fi
  done
  ((${#missing[@]})) && warn "not in your repos, skipped: ${missing[*]}"

  local new=()
  for p in "${keep[@]}"; do has_pkg "$p" || new+=("$p"); done
  info "${#keep[@]} packages, ${#new[@]} not installed yet"
  ((${#new[@]})) && info "new: ${new[*]}"

  # -Syu, never -Sy alone: Arch doesn't support partial upgrades.
  as_root pacman -Syu --needed --noconfirm "${keep[@]}"
  ok "packages installed"
}
