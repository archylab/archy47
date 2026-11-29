# Hardware detection: GPUs from sysfs, laptop profile from DMI. Sourced.
# shellcheck shell=bash

# Display controllers by vendor, as PCI addresses (e.g. 0000:00:02.0).
INTEL_GPUS=() NVIDIA_GPUS=() AMD_GPUS=() OTHER_GPUS=()

detect_gpus() {
  INTEL_GPUS=() NVIDIA_GPUS=() AMD_GPUS=() OTHER_GPUS=()
  local d class vendor
  for d in /sys/bus/pci/devices/*; do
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
  local conf=$PREDARCH_ROOT/hardware/$1/profile.conf
  [[ -f $conf ]] || return 1
  NAME="" STATUS="" DESCRIPTION="" MODELS=()
  # shellcheck source=/dev/null
  source "$conf"
}

profile_ids() {
  local d
  for d in "$PREDARCH_ROOT"/hardware/*/profile.conf; do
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
