#!/usr/bin/env bash
# Hardware detection and quirk tests on made-up machines (fake /sys and /proc trees).
# Run: tests/hardware.sh
set -uo pipefail
ARCHY47_ROOT=$(cd "$(dirname "$0")/.." && pwd)
export ARCHY47_ROOT DRY_RUN=1
# shellcheck source=/dev/null
source "$ARCHY47_ROOT/lib/common.sh"
# shellcheck source=/dev/null
source "$ARCHY47_ROOT/lib/hardware.sh"
# shellcheck source=/dev/null
source "$ARCHY47_ROOT/steps/40-hardware.sh"

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
FAILS=0 COUNT=0

# machine NAME: start a fresh fake tree, then describe it with the helpers below.
machine() {
  HW_ROOT=$TMP/$1; export HW_ROOT
  # shellcheck disable=SC2034  # read by lib/hardware.sh
  HW_SCANNED=0
  mkdir -p "$HW_ROOT"/{proc,sys/bus/pci/devices,sys/class/power_supply,sys/class/dmi/id}
  cpu GenuineIntel 0; ram 16; dmi_set chassis_type 3
}
cpu()     { printf 'processor\t: 0\nvendor_id\t: %s\ncpu family\t: 6\nmodel\t\t: %s\nmodel name\t: Test CPU\n' "$1" "$2" > "$HW_ROOT/proc/cpuinfo"; }
ram()     { printf 'MemTotal:       %d kB\nMemFree:        1000 kB\n' $(($1 * 1048576 * 97 / 100)) > "$HW_ROOT/proc/meminfo"; }
dmi_set() { printf '%s\n' "$2" > "$HW_ROOT/sys/class/dmi/id/$1"; }
# pci ADDR VENDOR DEVICE CLASS
pci() {
  local d=$HW_ROOT/sys/bus/pci/devices/$1; mkdir -p "$d"
  echo "$2" > "$d/vendor"; echo "$3" > "$d/device"; echo "$4" > "$d/class"
}
# battery NAME SCOPE (System, Device or "" for none)
battery() {
  local d=$HW_ROOT/sys/class/power_supply/$1; mkdir -p "$d"
  echo Battery > "$d/type"; echo 1 > "$d/present"; [[ -n $2 ]] && echo "$2" > "$d/scope"
  return 0
}

quirks() { matching_quirks | cut -d'|' -f1 | tr '\n' ' ' | sed 's/ $//'; }

expect() {   # expect LABEL GOT WANT
  COUNT=$((COUNT + 1))
  if [[ $2 == "$3" ]]; then printf '  ok    %s\n' "$1"
  else printf '  FAIL  %s\n        got:  %s\n        want: %s\n' "$1" "$2" "$3"; FAILS=$((FAILS + 1)); fi
}

echo "== hardware quirks"

machine raptor-laptop
cpu GenuineIntel 186; dmi_set chassis_type 10; pci 0000:00:02.0 0x8086 0xa7a0 0x030000
pci 0000:01:00.0 0x14c3 0x7925 0x028000
expect "Raptor Lake laptop with MT7925" "$(quirks)" "thermald intel-lpmd mt7925-bluetooth wifi-region"
expect "  codename" "$(intel_codename)" "Raptor Lake"
expect "  packages" "$(hardware_packages | tr '\n' ' ')" "thermald intel-lpmd "

machine thinkpad
cpu GenuineIntel 140; battery BAT0 ""; mkdir -p "$HW_ROOT/sys/devices/platform/thinkpad_acpi"
touch "$HW_ROOT/sys/devices/platform/thinkpad_acpi/dytc_lapmode"
expect "ThinkPad with lap mode: no thermald" "$(quirks)" "wifi-region"

machine amd-desktop
cpu AuthenticAMD 116; ram 32; battery hidpp_battery_0 Device
pci 0000:03:00.0 0x1002 0x744c 0x030000
expect "AMD desktop, mouse battery isn't a laptop" "$(quirks)" "wifi-region"
hw_scan; expect "  32 GB" "$HW_RAM_GIB" "32"

machine small-intel-desktop
cpu GenuineIntel 154; ram 8
expect "8 GB hybrid desktop: low memory, no lpmd" "$(quirks)" "wifi-region low-memory"

machine old-intel-laptop
cpu GenuineIntel 37; ram 4; battery BAT1 System
expect "pre-Sandy Bridge laptop, 4 GB" "$(quirks)" "wifi-region low-memory"

machine rog
cpu AuthenticAMD 117; dmi_set chassis_type 10
dmi_set sys_vendor "ASUSTeK COMPUTER INC."; dmi_set product_family "ROG Zephyrus G14"
expect "ASUS ROG" "$(quirks)" "asus-rog wifi-region"

machine surface
cpu GenuineIntel 140; dmi_set chassis_type 32
dmi_set sys_vendor "Microsoft Corporation"; dmi_set product_name "Surface Pro 7"
expect "Surface Pro" "$(quirks)" "thermald surface-wifi wifi-region"

machine macbook-2014
cpu GenuineIntel 69; dmi_set chassis_type 9; pci 0000:03:00.0 0x14e4 0x43a0 0x028000
expect "MacBook with BCM4360" "$(quirks)" "thermald broadcom-wifi wifi-region"

echo "== NVIDIA driver choice"
machine rtx4060; pci 0000:01:00.0 0x10de 0x28e0 0x030000
expect "RTX 4060 -> open" "$(nvidia_driver)" open
machine gtx1060; pci 0000:01:00.0 0x10de 0x1c20 0x030200
expect "GTX 1060 -> legacy" "$(nvidia_driver)" legacy
machine gt630; pci 0000:01:00.0 0x10de 0x0f00 0x030000
expect "GT 630 -> nouveau" "$(nvidia_driver)" nouveau
machine nvidia-audio-only; pci 0000:01:00.1 0x10de 0x22bc 0x040300
expect "NVIDIA audio function isn't a GPU" "$(nvidia_driver)" nouveau

echo "== Secure Boot"
machine sb-on; mkdir -p "$HW_ROOT/sys/firmware/efi/efivars"
printf '\x06\x00\x00\x00\x01' > "$HW_ROOT/sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c"
expect "on" "$(secure_boot_on && echo yes || echo no)" yes
printf '\x06\x00\x00\x00\x00' > "$HW_ROOT/sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c"
expect "off" "$(secure_boot_on && echo yes || echo no)" no

echo "== quirks.conf"
unknown=$(machine any; matching_quirks 2>&1 >/dev/null)
expect "every condition is known" "$unknown" ""
while read -r f; do
  expect "quirk_$f has a row" "$(grep -c "^${f//_/-} " "$ARCHY47_ROOT/hardware/quirks.conf")" 1
done < <(sed -n 's/^quirk_\([a-z0-9_]*\)().*/\1/p' "$ARCHY47_ROOT/steps/40-hardware.sh")

echo
if ((FAILS)); then echo "$FAILS of $COUNT failed"; exit 1; fi
echo "all $COUNT passed"
