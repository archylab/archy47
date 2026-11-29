# shellcheck shell=bash
# Pick the hardware profile: --profile, else DMI match, else generic.

select_profile() {
  step "Hardware"
  detect_gpus
  info "Machine: $(dmi sys_vendor) $(dmi product_name)"
  info "GPU:     $(gpu_summary)"
  hw_scan
  [[ -n $(intel_codename) ]] && info "CPU:     Intel $(intel_codename)"
  NVIDIA_DRIVER=""
  if ((${#NVIDIA_GPUS[@]})); then
    NVIDIA_DRIVER=$(nvidia_driver)
    case $NVIDIA_DRIVER in
      open)   info "NVIDIA:  RTX 20 / GTX 16 or newer, NVIDIA's open driver" ;;
      legacy) warn "This NVIDIA GPU (GTX 10 series or older) isn't supported by NVIDIA's current driver."
              warn "Using the open-source nouveau driver. NVIDIA's legacy driver is in the AUR: nvidia-580xx-dkms" ;;
      *)      warn "This NVIDIA GPU is too old for NVIDIA's drivers; using the open-source nouveau driver." ;;
    esac
    if [[ $NVIDIA_DRIVER = open ]] && secure_boot_on; then
      warn "Secure Boot is on: the NVIDIA driver isn't signed and won't load."
      warn "Switch Secure Boot off in the firmware settings (or sign the modules yourself)."
    fi
  fi
  export NVIDIA_DRIVER

  if [[ -n $PROFILE ]]; then
    load_profile "$PROFILE" || die "no such profile: $PROFILE (see --list-profiles)"
  elif PROFILE=$(match_profile); then
    load_profile "$PROFILE"
  else
    PROFILE=generic
    load_profile generic
    if [[ $(dmi product_name) == Predator* ]]; then
      warn "This Predator model has no profile yet. Using the generic profile:"
      warn "the desktop works, but fan control, thermal profiles and the Turbo key are not set up."
      warn "See README.md > Adding a laptop to help add it."
    fi
  fi
  ok "$NAME · $(gpu_summary) graphics"
  info "$DESCRIPTION"
  [[ $STATUS = tested || $PROFILE = generic ]] || confirm "This profile is not marked tested. Continue?" || die "cancelled"
  export PROFILE
}
