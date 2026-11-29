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
#   --gaming         also install Steam, gamemode and MangoHud
#   --no-ai          skip Claude Code, Codex, Grok and Antigravity
#   --no-archpilot   skip the archpilot AI assistant
#   --yes            don't ask before each step
set -Eeuo pipefail

PREDARCH_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export PREDARCH_ROOT
# shellcheck source=lib/common.sh
source "$PREDARCH_ROOT/lib/common.sh"

PROFILE=""
WITH_GAMING=0
WITH_AI=1
WITH_ARCHPILOT=1
LIST_PROFILES=0

usage() { sed -n '2,/^set -Eeuo/{/^set/d;s/^# \{0,1\}//;p}' "$0"; }

while (($#)); do
  case $1 in
    --dry-run)       DRY_RUN=1 ;;
    --profile)       PROFILE=${2:?--profile needs a name}; shift ;;
    --profile=*)     PROFILE=${1#*=} ;;
    --gaming)        WITH_GAMING=1 ;;
    --no-gaming)     WITH_GAMING=0 ;;
    --no-ai)         WITH_AI=0 ;;
    --no-archpilot)  WITH_ARCHPILOT=0 ;;
    --yes|-y)        ASSUME_YES=1 ;;
    --list-profiles) LIST_PROFILES=1 ;;
    -h|--help)       usage; exit 0 ;;
    *)               die "unknown option: $1 (see --help)" ;;
  esac
  shift
done
export DRY_RUN ASSUME_YES WITH_GAMING WITH_AI PROFILE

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

START_TIME=$SECONDS; export START_TIME
preflight
select_profile
ask_git_identity
[[ $WITH_AI = 1 ]] && start_user_apps     # downloads in the background while pacman runs
install_packages
apply_git_identity
install_system
install_boot
install_hardware
install_user_config
[[ $WITH_ARCHPILOT = 1 ]] && install_archpilot
install_branding
[[ $WITH_AI = 1 ]] && wait_user_apps
finish
