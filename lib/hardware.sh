# Hardware detection: GPUs from sysfs, laptop profile from DMI. Sourced.
# shellcheck shell=bash

# Display controllers by vendor, as PCI addresses (e.g. 0000:00:02.0).
INTEL_GPUS=() NVIDIA_GPUS=() AMD_GPUS=() OTHER_GPUS=()

detect_gpus() {
  INTEL_GPUS=() NVIDIA_GPUS=() AMD_GPUS=() OTHER_GPUS=()
  local d class vendor
  for d in "${HW_ROOT:-}"/sys/bus/pci/devices/*; do
    [[ -r $d/class ]] || continue
    class=$(<"$d/class") vendor=$(<"$d/vendor")
    # 0x0300 VGA, 0x0302 3D controller, 0x0380 other display controller
    [[ $class == 0x0300* || $class == 0x0302* || $class == 0x0380* ]] || continue
    case $vendor in
      0x8086) INTEL_GPUS+=("${d##*/}") ;;
      0x10de) NVIDIA_GPUS+=("${d##*/}") ;;
      0x1002) AMD_GPUS+=("${d##*/}") ;;
      *)      OTHER_GPUS+=("${d##*/}") ;;   # virtio, VMware, ...
    esac
  done
}

gpu_summary() {
  local parts=()
  ((${#INTEL_GPUS[@]}))  && parts+=("Intel")
  ((${#AMD_GPUS[@]}))    && parts+=("AMD")
  ((${#NVIDIA_GPUS[@]})) && parts+=("NVIDIA")
  ((${#OTHER_GPUS[@]}))  && parts+=("other")
  ((${#parts[@]})) || parts=("none detected")
  local IFS=+; echo "${parts[*]}"
}

# Profiles live in hardware/<id>/profile.conf and set:
#   NAME, STATUS (tested|community|wip), DESCRIPTION, MODELS (DMI product_name values)
load_profile() {
  local conf=$ARCHY47_ROOT/hardware/$1/profile.conf
  [[ -f $conf ]] || return 1
  NAME="" STATUS="" DESCRIPTION="" MODELS=()
  # shellcheck source=/dev/null
  source "$conf"
}

profile_ids() {
  local d
  for d in "$ARCHY47_ROOT"/hardware/*/profile.conf; do
    d=${d%/profile.conf}; echo "${d##*/}"
  done
}

# Print the id of the profile whose MODELS contains this machine's product name.
match_profile() {
  local product id m
  product=$(dmi product_name)
  [[ -n $product ]] || return 1
  for id in $(profile_ids); do
    [[ $id = generic ]] && continue
    load_profile "$id" || continue
    for m in "${MODELS[@]}"; do
      [[ $m = "$product" ]] && { echo "$id"; return 0; }
    done
  done
  return 1
}

list_profiles() {
  local matched id
  matched=$(match_profile || true)
  printf 'This machine: %s %s (GPU: %s)\n\n' "$(dmi sys_vendor)" "$(dmi product_name)" "$(detect_gpus; gpu_summary)"
  for id in $(profile_ids); do
    load_profile "$id"
    printf '  %-26s %-10s %s%s\n' "$id" "[$STATUS]" "$NAME" "$([[ $id = "$matched" ]] && echo '   <- this machine')"
    printf '  %-37s %s\n' "" "$DESCRIPTION"
  done
}

# ---------------------------------------------------------------- machine facts
# hw_scan reads the machine once into HW_* variables; the quirk rules in
# hardware/quirks.conf are then decided from those facts alone. Everything comes from
# /sys and /proc. lspci is never used: it reads PCI config space, and that wakes a
# runtime-suspended discrete GPU. HW_ROOT points the scan at a fake tree (tests).

# Intel family-6 model numbers we tell apart, with the big.LITTLE ("hybrid") ones marked *.
declare -gA INTEL_CODENAME=(
  [42]="Sandy Bridge" [58]="Ivy Bridge" [60]="Haswell" [69]="Haswell" [61]="Broadwell"
  [78]="Skylake" [142]="Kaby Lake" [126]="Ice Lake" [140]="Tiger Lake" [141]="Tiger Lake"
  [151]="Alder Lake*" [154]="Alder Lake*" [183]="Raptor Lake*" [186]="Raptor Lake*"
  [191]="Raptor Lake*" [170]="Meteor Lake*" [172]="Meteor Lake*" [181]="Arrow Lake*"
  [189]="Lunar Lake*" [204]="Panther Lake*" [213]="Wildcat Lake*"
)

# DMI chassis types that mean a portable machine (SMBIOS spec, table 17).
HW_PORTABLE_CHASSIS=" 8 9 10 11 14 30 31 32 "

hw_read() { local v; v=$(cat "${HW_ROOT:-}$1" 2>/dev/null) && printf '%s' "$v"; }

hw_scan() {
  local d f key val vendor class
  HW_CPU_VENDOR="" HW_CPU_MODEL=0
  while IFS=: read -r key val; do
    key=${key%"${key##*[![:space:]]}"} val=${val# }
    case $key in
      vendor_id) HW_CPU_VENDOR=$val ;;
      model)     HW_CPU_MODEL=$val; break ;;
    esac
  done < "${HW_ROOT:-}/proc/cpuinfo"

  read -r _ val _ < <(grep -m1 '^MemTotal:' "${HW_ROOT:-}/proc/meminfo")
  HW_RAM_GIB=$(( (val + 1048575) / 1048576 ))   # rounded up: an 8 GB machine shows ~7.6

  HW_PCI=" " HW_NVIDIA_TOP=0
  for d in "${HW_ROOT:-}"/sys/bus/pci/devices/*; do
    [[ -r $d/vendor ]] || continue
    vendor=$(<"$d/vendor") val=$(<"$d/device") class=$(<"$d/class")
    HW_PCI+="${vendor#0x}:${val#0x} "
    [[ $vendor == 0x10de && $class == 0x03* ]] && ((val > HW_NVIDIA_TOP)) && HW_NVIDIA_TOP=$((val))
  done

  HW_VENDOR=$(hw_read /sys/class/dmi/id/sys_vendor)
  HW_PRODUCT=$(hw_read /sys/class/dmi/id/product_name)
  HW_FAMILY=$(hw_read /sys/class/dmi/id/product_family)

  # Portable: the firmware says so, or a battery powers the system. Batteries scoped
  # "Device" belong to mice and headsets, so they don't count.
  HW_PORTABLE=0
  [[ $HW_PORTABLE_CHASSIS == *" $(hw_read /sys/class/dmi/id/chassis_type) "* ]] && HW_PORTABLE=1
  for f in "${HW_ROOT:-}"/sys/class/power_supply/*; do
    ((HW_PORTABLE)) && break
    [[ $(hw_read "${f#"${HW_ROOT:-}"}/type") == Battery ]] || continue
    [[ $(hw_read "${f#"${HW_ROOT:-}"}/scope") == Device ]] && continue
    [[ $(hw_read "${f#"${HW_ROOT:-}"}/present") == 0 ]] && continue
    HW_PORTABLE=1
  done
  HW_SCANNED=1
}

# Intel CPU name, e.g. "Raptor Lake", or empty.
intel_codename() {
  ((${HW_SCANNED:-0})) || hw_scan
  [[ $HW_CPU_VENDOR == GenuineIntel ]] || return 0
  local n=${INTEL_CODENAME[$HW_CPU_MODEL]:-}
  printf '%s' "${n%\*}"
}

# hw_is WORD: one condition from quirks.conf. "!WORD" negates it.
hw_is() {
  ((${HW_SCANNED:-0})) || hw_scan
  local w=$1 id
  if [[ $w == !* ]]; then ! hw_is "${w#!}"; return; fi
  case $w in
    always)       return 0 ;;
    intel)        [[ $HW_CPU_VENDOR == GenuineIntel ]] ;;
    amd)          [[ $HW_CPU_VENDOR == AuthenticAMD ]] ;;
    portable)     ((HW_PORTABLE)) ;;
    intel-hybrid) [[ $HW_CPU_VENDOR == GenuineIntel && ${INTEL_CODENAME[$HW_CPU_MODEL]:-} == *\* ]] ;;
    cpu-model\>=*) ((HW_CPU_MODEL >= ${w#cpu-model>=})) ;;
    ram\<=*)      ((HW_RAM_GIB <= ${w#ram<=})) ;;
    pci=*)        local IFS=,
                  for id in ${w#pci=}; do [[ $HW_PCI == *" ${id,,} "* ]] && return 0; done
                  return 1 ;;
    vendor=*)     [[ ${HW_VENDOR,,} == "${w#vendor=}"* ]] ;;
    family~*)     [[ ${HW_FAMILY,,} == *"${w#family~}"* ]] ;;
    product~*)    [[ ${HW_PRODUCT,,} == *"${w#product~}"* ]] ;;
    lapmode)      [[ -e ${HW_ROOT:-}/sys/devices/platform/thinkpad_acpi/dytc_lapmode ]] ;;
    networkd)     [[ -z ${HW_ROOT:-} ]] && systemctl is-enabled --quiet systemd-networkd.service iwd.service 2>/dev/null ;;
    *)            warn "quirks.conf: unknown condition '$w'"; return 1 ;;
  esac
}

# NVIDIA driver, from the newest NVIDIA GPU's PCI device ID (it rises with each generation):
#   open     0x1e00 and up: Turing (RTX 20, GTX 16) and newer, run by nvidia-open
#   legacy   0x1340-0x1dff: Maxwell, Pascal, Volta, which nvidia-open has never supported
#   nouveau  anything older
nvidia_driver() {
  ((${HW_SCANNED:-0})) || hw_scan
  if ((HW_NVIDIA_TOP >= 0x1e00)); then echo open
  elif ((HW_NVIDIA_TOP >= 0x1340)); then echo legacy
  else echo nouveau
  fi
}

# Secure Boot on in the firmware: unsigned DKMS/NVIDIA modules won't load. The variable's
# fifth byte (after four bytes of attributes) is 1 when it is on.
secure_boot_on() {
  local f b
  for f in "${HW_ROOT:-}"/sys/firmware/efi/efivars/SecureBoot-*; do
    [[ -r $f ]] || continue
    b=$(od -An -tu1 -j4 -N1 "$f" 2>/dev/null)
    ((b == 1)) && return 0
  done
  return 1
}
