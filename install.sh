#!/usr/bin/env bash
# Predarch installer.
#
# Turns an existing Arch Linux install into Predarch: Hyprland (Lua config),
# DankMaterialShell, archpilot, and the drivers and tuning for supported
# Acer Predator laptops.
#
# Run it as your normal user (it asks for sudo when it needs root):
#   ./install.sh                 interactive install
#   ./install.sh --dry-run       show everything it would do, change nothing
#   ./install.sh --list-profiles show the hardware profiles and which one matches
#
# Options:
#   --profile NAME   use this hardware profile instead of auto-detecting
#   --no-gaming      skip Steam, gamemode and MangoHud
#   --no-archpilot   skip the archpilot AI assistant
#   --yes            don't ask before each step
set -Eeuo pipefail

PREDARCH_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export PREDARCH_ROOT
# shellcheck source=lib/common.sh
source "$PREDARCH_ROOT/lib/common.sh"

PROFILE=""
WITH_GAMING=1
WITH_ARCHPILOT=1
LIST_PROFILES=0

usage() { sed -n '2,/^set -Eeuo/{/^set/d;s/^# \{0,1\}//;p}' "$0"; }

while (($#)); do
  case $1 in
    --dry-run)       DRY_RUN=1 ;;
    --profile)       PROFILE=${2:?--profile needs a name}; shift ;;
    --profile=*)     PROFILE=${1#*=} ;;
    --no-gaming)     WITH_GAMING=0 ;;
    --no-archpilot)  WITH_ARCHPILOT=0 ;;
    --yes|-y)        ASSUME_YES=1 ;;
    --list-profiles) LIST_PROFILES=1 ;;
    -h|--help)       usage; exit 0 ;;
    *)               die "unknown option: $1 (see --help)" ;;
  esac
  shift
done
export DRY_RUN ASSUME_YES WITH_GAMING PROFILE

# shellcheck source=lib/hardware.sh
source "$PREDARCH_ROOT/lib/hardware.sh"

if [[ $LIST_PROFILES = 1 ]]; then
  list_profiles
  exit 0
fi

for s in "$PREDARCH_ROOT"/steps/[0-9]*.sh; do
  # shellcheck source=/dev/null
  source "$s"
done

printf '%sPredarch%s %s\n' "$_c_step" "$_c_off" "$(cat "$PREDARCH_ROOT/VERSION")"
[[ $DRY_RUN = 1 ]] && info "dry run: nothing will be changed"

preflight
select_profile
install_packages
install_system
install_hardware
install_user_config
[[ $WITH_ARCHPILOT = 1 ]] && install_archpilot
install_branding
finish
