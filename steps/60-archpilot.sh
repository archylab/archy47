# shellcheck shell=bash
# archpilot: chat with Claude Code, Codex or Grok to change the setup (sandboxed, undoable).

install_archpilot() {
  step "archpilot"
  # Tell archpilot's assistants what machine they're on.
  local hw="$NAME" gpus
  gpus=$(gpu_summary)
  [[ $PROFILE = generic ]] && hw="$(dmi sys_vendor) $(dmi product_name)"
  ((${#NVIDIA_GPUS[@]})) && ((${#INTEL_GPUS[@]} + ${#AMD_GPUS[@]})) \
    && gpus+=" hybrid; use prime-run to start an app on the NVIDIA GPU"
  printf '%s (GPU: %s)\n' "$hw" "$gpus" | write_root_file /etc/predarch/hardware

  run "$PREDARCH_ROOT/archpilot/install.sh"
  local cli
  for cli in claude codex grok; do has_cmd "$cli" && return 0; done
  info "archpilot needs at least one AI CLI, signed in with your own account:"
  info "  Claude Code: https://claude.com/claude-code   Codex: https://github.com/openai/codex"
}
