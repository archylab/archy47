# shellcheck shell=bash
# archpilot: chat with Claude Code, Codex or Grok to change the setup (sandboxed, undoable).

install_archpilot() {
  step "archpilot"
  # Tell archpilot's assistants what machine they're on.
  local hw="$NAME" gpus
  gpus=$(gpu_summary)
  [[ $PROFILE = generic ]] && hw="$(dmi sys_vendor) $(dmi product_name)"
  [[ $NVIDIA_DRIVER = open ]] && ((${#INTEL_GPUS[@]} + ${#AMD_GPUS[@]})) \
    && gpus+=" hybrid; use prime-run to start an app on the NVIDIA GPU"
  printf '%s (GPU: %s)\n' "$hw" "$gpus" | write_root_file /etc/archy47/hardware

  run "$ARCHY47_ROOT/archpilot/install.sh"
  ok "Super+Shift+A: change anything by chatting with Claude, Codex, Grok or Antigravity"
}
