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
  case $NVIDIA_DRIVER in
    open)    mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list gpu-nvidia) ;;
    legacy|nouveau) mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list gpu-nouveau) ;;
  esac
  ((${#OTHER_GPUS[@]}))  && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list gpu-generic)
  [[ $WITH_AI = 1 ]] && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list apps)
  [[ $WITH_AI = 0 ]] && mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list apps | grep -vx openai-codex)
  local x
  for x in $EXTRAS; do mapfile -t -O "${#PKGS[@]}" PKGS < <(read_pkg_list "extras-$x"); done

  hw_scan
  case $HW_CPU_VENDOR in
    GenuineIntel) PKGS+=(intel-ucode) ;;
    AuthenticAMD) PKGS+=(amd-ucode) ;;
  esac
  mapfile -t -O "${#PKGS[@]}" PKGS < <(hardware_packages)

  local extra=$ARCHY47_ROOT/hardware/$PROFILE/packages.txt
  [[ -f $extra ]] && mapfile -t -O "${#PKGS[@]}" PKGS < <(sed -e 's/#.*//' -e 's/[[:space:]]\+$//' -e '/^$/d' "$extra")

  # 32-bit graphics libraries are only for Steam and other 32-bit games.
  has_extra gaming || mapfile -t PKGS < <(printf '%s\n' "${PKGS[@]}" | grep -v '^lib32-')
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
  # A system fresh from the USB image has no sync databases yet; then nothing can be
  # checked, so everything goes to pacman -Syu, which syncs first.
  local available missing=() keep=() p
  available=$( { pacman -Slq; pacman -Qq; } 2>/dev/null | sort -u)
  if [[ -z $(pacman -Slq core 2>/dev/null | head -1) && ${OFFLINE:-0} != 1 ]]; then
    keep=("${PKGS[@]}")
  else
    for p in "${PKGS[@]}"; do
      if grep -qxF "$p" <<<"$available"; then keep+=("$p"); else missing+=("$p"); fi
    done
  fi
  ((${#missing[@]})) && warn "not in your repos, skipped: ${missing[*]}"

  local new=()
  for p in "${keep[@]}"; do has_pkg "$p" || new+=("$p"); done
  info "${#keep[@]} packages, ${#new[@]} not installed yet"
  ((${#new[@]})) && info "new: ${new[*]}"

  if [[ ${OFFLINE:-0} = 1 ]]; then
    ((${#new[@]})) && warn "offline, not installed yet: ${new[*]}"
    ok "offline: $((${#keep[@]} - ${#new[@]})) of ${#keep[@]} already on the disk"
    return 0
  fi

  # -Syu, never -Sy alone: Arch doesn't support partial upgrades.
  if verbose; then
    as_root pacman -Syu --needed --noconfirm "${keep[@]}"
  else
    pacman_with_progress -Syu --needed --noconfirm "${keep[@]}"
  fi
  ok "${#new[@]} installed, ${#keep[@]} in total"
}

# pacman with its output in the log and a progress bar on the status line.
# Without a terminal pacman prints "Packages (N) ...", then one "<pkg> downloading..."
# and one "installing <pkg>..." line per package, so count those.
pacman_with_progress() {
  local line total=0 down=0 inst=0
  log "\$ sudo pacman $*"
  spin_text "$(title_fmt "$STEP_TITLE")  ${C_DIM}syncing package databases$C_OFF"
  sudo pacman "$@" 2>&1 | while IFS= read -r line; do
    printf '%s\n' "$line" >>"$LOG"
    case $line in
      Packages\ \(*\)*) total=${line#Packages (}; total=${total%%)*} ;;
      *" downloading..."*) down=$((down + 1)); ((total)) && progress "$down" "$total" "downloading" ;;
      installing\ *|upgrading\ *|reinstalling\ *)
        inst=$((inst + 1)); ((total)) && progress "$inst" "$total" "installing" ;;
      *"post-transaction hooks"*) spin_text "$(title_fmt "$STEP_TITLE")  ${C_DIM}finishing up$C_OFF" ;;
    esac
  done
  local status=${PIPESTATUS[0]}
  ((status == 0)) || die "pacman failed (exit $status)"
}
