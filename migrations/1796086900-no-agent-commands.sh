# shellcheck shell=bash
# scope: system
# The agent surface and archpilot are gone: agents run in a terminal like any program
# (claude, codex, grok, agy are still installed). This takes their commands out and
# brings the archelon-plugin-create that opens an agent in a terminal instead.

bin=${ARCHELON_BIN:-/usr/local/bin}
for f in archelon-agent archelon-ask; do
  [[ -e $bin/$f || -L $bin/$f ]] && as_root rm -f "$bin/$f"
done
[[ -f $ARCHELON_ROOT/system/usr/local/bin/archelon-plugin-create ]] && install_plugin_system
# archelon-shell restart stops a shell left running from another build (no second bar).
[[ -L $bin/archelon-shell ]] || install_root_file system/usr/local/bin/archelon-shell "$bin/archelon-shell" 755
info "agents: the agent surface's commands are gone (run claude, codex, grok or agy in a terminal)"
