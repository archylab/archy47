# shellcheck shell=bash
# Detect the GPUs and pick Arch's driver for an NVIDIA card. No per-model profiles:
# every machine gets the same desktop and the official or community drivers.

detect_hardware() {
  step "Hardware"
  detect_gpus
  info "Machine: $(dmi sys_vendor) $(dmi product_name)"
  info "GPU:     $(gpu_summary)"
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
  ok "$(gpu_summary) graphics"
}
