#!/usr/bin/env bash
# Archy47 installer.
#
# Turns an existing Arch Linux install into Archy47, agentic Linux for gamers and
# developers: Hyprland (Lua config), DankMaterialShell, archpilot, and the drivers
# and tuning for supported gaming laptops.
#
# Run it as your normal user (it asks for sudo when it needs root):
#   ./install.sh                 interactive install
#   ./install.sh --dry-run       show everything it would do, change nothing
#   ./install.sh --list-profiles show the hardware profiles and which one matches
#
# Options:
#   --profile NAME   use this hardware profile instead of auto-detecting
#   --with=LIST      extras, comma-separated: dev, creative, office, social, gaming
#                    (asked at the start if not given)
#   --gaming         same as --with=gaming
#   --no-ai          skip Claude Code, Codex, Grok and Antigravity
#   --no-archpilot   skip the archpilot AI assistant
#   --yes            don't ask before each step
set -Eeuo pipefail

ARCHY47_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export ARCHY47_ROOT
# shellcheck source=lib/common.sh
source "$ARCHY47_ROOT/lib/common.sh"

PROFILE=""
EXTRAS="" EXTRAS_SET=0
WITH_AI=1
WITH_ARCHPILOT=1
LIST_PROFILES=0

usage() { sed -n '2,/^set -Eeuo/{/^set/d;s/^# \{0,1\}//;p}' "$0"; }

while (($#)); do
  case $1 in
    --dry-run)       DRY_RUN=1 ;;
    --profile)       PROFILE=${2:?--profile needs a name}; shift ;;
    --profile=*)     PROFILE=${1#*=} ;;
    --with=*)        EXTRAS+=",${1#*=}"; EXTRAS_SET=1 ;;
    --with)          EXTRAS+=",${2:?--with needs a list}"; EXTRAS_SET=1; shift ;;
    --gaming)        EXTRAS+=",gaming"; EXTRAS_SET=1 ;;
    --no-gaming)     EXTRAS_SET=1 ;;
    --no-ai)         WITH_AI=0 ;;
    --no-archpilot)  WITH_ARCHPILOT=0 ;;
    --yes|-y)        ASSUME_YES=1 ;;
    --list-profiles) LIST_PROFILES=1 ;;
    -h|--help)       usage; exit 0 ;;
    *)               die "unknown option: $1 (see --help)" ;;
  esac
  shift
done
export DRY_RUN ASSUME_YES EXTRAS EXTRAS_SET WITH_AI PROFILE

# shellcheck source=lib/hardware.sh
source "$ARCHY47_ROOT/lib/hardware.sh"

if [[ $LIST_PROFILES = 1 ]]; then
  list_profiles
  exit 0
fi

for s in "$ARCHY47_ROOT"/steps/[0-9]*.sh; do
  # shellcheck source=/dev/null
  source "$s"
done

banner
[[ $DRY_RUN = 1 ]] && printf '     %sDry run: shows every step, changes nothing.%s\n' "$C_DIM" "$C_OFF"

START_TIME=$SECONDS; export START_TIME
preflight
select_profile
ask_git_identity
choose_extras
[[ $WITH_AI = 1 ]] && start_user_apps     # downloads in the background while pacman runs
install_packages
install_browser
apply_git_identity
install_system
install_boot
install_hardware
install_user_config
[[ $WITH_ARCHPILOT = 1 ]] && install_archpilot
install_branding
init_updates
[[ $WITH_AI = 1 ]] && wait_user_apps
finish
