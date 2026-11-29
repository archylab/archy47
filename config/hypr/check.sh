#!/bin/sh
# Validate the Hyprland config; with --reload, also apply it to the running session.
# Exit 0 = ok, 1 = errors (printed). Safe to run from agents.
cfg="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua"
out=$(Hyprland --verify-config -c "$cfg" 2>&1 | sed -n '/Config parsing result/,$p' | tail -n +3)
echo "$out"
echo "$out" | grep -qx 'config ok' || exit 1

if [ "$1" = "--reload" ] && [ -n "$HYPRLAND_INSTANCE_SIGNATURE" ]; then
  hyprctl reload >/dev/null
  errs=$(hyprctl configerrors)
  if [ -n "$(echo "$errs" | tr -d '[:space:]')" ]; then
    echo "$errs"
    exit 1
  fi
  echo "reloaded"
fi
