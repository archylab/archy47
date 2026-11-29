# shellcheck shell=bash
# Run the hardware profile's own setup, if it has one.

install_hardware() {
  local script=$PREDARCH_ROOT/hardware/$PROFILE/install.sh
  [[ -f $script ]] || return 0
  step "Hardware: $NAME"
  # shellcheck source=/dev/null
  source "$script"
  declare -F profile_install >/dev/null || die "hardware/$PROFILE/install.sh has no profile_install()"
  profile_install
}
