#!/bin/bash
# Install archpilot for one user. No root needed.
#   ./install.sh                      install into your own $HOME (run this on the Arch machine)
#   ./install.sh /mnt/home/alice      install into another home, e.g. a mounted Arch root
set -euo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
DEST_HOME="${1:-$HOME}"
[ -d "$DEST_HOME" ] || { echo "no such home: $DEST_HOME" >&2; exit 1; }
[ "$(id -u)" -ne 0 ] || { echo "run this as your normal user, not root" >&2; exit 1; }

app="$DEST_HOME/.local/share/archpilot"
mkdir -p "$app" "$DEST_HOME/.local/bin" "$DEST_HOME/.local/share/applications"
install -m 644 "$SRC/archpilot.py" "$SRC/tui.py" "$SRC/README.md" "$app/"
# The web app, prebuilt from web/ (no Node needed here). Replace it whole, so old bundles go.
[ -f "$SRC/ui/index.html" ] || { echo "archpilot/ui is missing: run npm run build in archpilot/web" >&2; exit 1; }
rm -rf "$app/ui.new" "$app/ui.html"
cp -r "$SRC/ui" "$app/ui.new"
if [ -d "$app/ui" ] && [ ! -L "$app/ui" ]; then rm -rf "$app/ui"; fi
rm -f "$app/ui"
mv "$app/ui.new" "$app/ui"
install -Dm 644 "$SRC/archpilot.svg" "$DEST_HOME/.local/share/icons/hicolor/scalable/apps/archpilot.svg"

cat > "$DEST_HOME/.local/bin/archpilot" <<'EOF'
#!/bin/sh
exec python3 "$HOME/.local/share/archpilot/archpilot.py" "$@"
EOF
chmod 755 "$DEST_HOME/.local/bin/archpilot"

cat > "$DEST_HOME/.local/share/applications/archpilot.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=archpilot
GenericName=AI setup assistant
Comment=Chat with Claude Code, Codex or Grok to change your desktop setup (sandboxed, undoable)
Exec=sh -c '"$HOME/.local/bin/archpilot"'
Icon=archpilot
Terminal=false
Categories=Settings;Utility;
Keywords=ai;claude;codex;grok;settings;config;hyprland;
StartupWMClass=archpilot
EOF

# Hyprland keybind: Super+A (Super+Shift+A if Super+A is taken) in the optional user.local module.
hypr="$DEST_HOME/.config/hypr"
if [ -f "$hypr/hyprland.lua" ]; then
  local_lua="$hypr/user/local.lua"
  mkdir -p "$hypr/user"
  # Older installs bound archpilot to Super+A; Archy47's agent surface uses that now.
  if grep -qs 'pcall(hl.bind, "SUPER + A", .*archpilot' "$local_lua" && grep -qsE 'M\("A"\)' "$hypr/user/binds.lua"; then
    sed -i 's/pcall(hl.bind, "SUPER + A", \(.*archpilot\)/pcall(hl.bind, "SUPER + SHIFT + A", \1/' "$local_lua"
    key="SUPER + SHIFT + A"
    echo "Keybind: moved archpilot to $key (Super+A opens the agent surface)"
  fi
  if ! grep -qs "archpilot" "$local_lua"; then
    key="SUPER + A"
    if grep -rqsE 'M\("A"\)|"SUPER \+ A"' "$hypr/user/" ; then key="SUPER + SHIFT + A"; fi
    [ -f "$local_lua" ] || printf -- '-- Per-machine tweaks, loaded last by hyprland.lua (optional module).\n' > "$local_lua"
    cat >> "$local_lua" <<EOF

-- archpilot: chat with Claude Code / Codex / Grok to change this setup.
do
  local ok, err = pcall(hl.bind, "$key", hl.dsp.exec_cmd(os.getenv("HOME") .. "/.local/bin/archpilot"),
                        { description = "archpilot: change your setup by chatting" })
  if not ok then error("archpilot bind: " .. tostring(err)) end
end
EOF
    echo "Keybind: $key  (in ~/.config/hypr/user/local.lua)"
  fi
  if grep -qs 'load("user.local"' "$hypr/hyprland.lua"; then :; else
    echo "note: hyprland.lua doesn't load user.local; add  load(\"user.local\", true)  to use the keybind" >&2
  fi
fi

for b in python3 git bwrap; do
  if [ "$DEST_HOME" = "$HOME" ] && ! command -v "$b" >/dev/null; then
    echo "warning: $b is missing (sudo pacman -S ${b/bwrap/bubblewrap})" >&2
  fi
done
echo "Installed archpilot to $app"
echo "Start it with ${key:-its keybind}, from the app launcher, or by running: archpilot"
