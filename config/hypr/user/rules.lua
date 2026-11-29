-- Window and layer rules. Give every rule a unique `name`.
hl.window_rule({ name = "suppress-maximize-events", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({ name = "dms-float", match = { class = "^(dev\\.duxlabs\\.shell|org\\.quickshell)$" }, float = true })
hl.window_rule({ name = "pavucontrol-float", match = { class = "^(org\\.pulseaudio\\.pavucontrol)$" }, float = true })
hl.window_rule({
  name = "fix-xwayland-drags",
  match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
  no_focus = true,
})

-- Agent surface (Super + `): a full-height area for AI agents over a dimmed desktop.
-- Each agent is a tiled window on special:agent, so several sit side by side
-- (Super + Shift + ` adds one).
hl.workspace_rule({
  workspace = "special:agent",
  animation = "slidevert",
  gaps_out = { top = 8, right = 24, bottom = 62, left = 24 },  -- bottom: room for the shortcut hints
})
hl.window_rule({
  name = "agent-console",
  match = { class = "^predarch\\.agent$" },
  workspace = "special:agent",
})
