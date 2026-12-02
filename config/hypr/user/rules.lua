-- Window and layer rules. Give every rule a unique `name`.
-- Apps' own maximise requests are ignored (tiling decides sizes); the Classic desktop
-- (user/classic.lua) turns this off, so their maximise buttons work there.
local suppress_maximize = hl.window_rule({ name = "suppress-maximize-events", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({ name = "dms-float", match = { class = "^(archelon\\.shell|org\\.quickshell)$" }, float = true })
hl.window_rule({ name = "pavucontrol-float", match = { class = "^(org\\.pulseaudio\\.pavucontrol)$" }, float = true })
hl.window_rule({
  name = "fix-xwayland-drags",
  match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
  no_focus = true,
})

return { suppress_maximize = suppress_maximize }
