# shellcheck shell=bash
# Pick the hardware profile: --profile, else DMI match, else generic.

select_profile() {
  step "Detecting hardware"
  detect_gpus
  info "Machine: $(dmi sys_vendor) $(dmi product_name)"
  info "GPU:     $(gpu_summary)"

  if [[ -n $PROFILE ]]; then
    load_profile "$PROFILE" || die "no such profile: $PROFILE (see --list-profiles)"
  elif PROFILE=$(match_profile); then
    load_profile "$PROFILE"
  else
    PROFILE=generic
    load_profile generic
    if [[ $(dmi product_name) == Predator* ]]; then
      warn "This Predator model has no profile yet. Using the generic profile:"
      warn "the desktop works, but PredatorSense features (fan, RGB, Turbo key) are not set up."
      warn "See README.md > Adding a laptop to help add it."
    fi
  fi
  ok "Profile: $PROFILE ($NAME) [$STATUS]"
  info "$DESCRIPTION"
  [[ $STATUS = tested || $PROFILE = generic ]] || confirm "This profile is not marked tested. Continue?" || die "cancelled"
  export PROFILE
}
