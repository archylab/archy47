-- Look and feel.
-- NOT here (DMS owns them and loads after this file, so setting them here does nothing):
--   gaps_in, gaps_out, border_size, resize_on_border, rounding, blur.passes -> dms/layout.lua
--   border / group colours                                                 -> dms/colors.lua (from wallpaper)
-- Change those in DMS Settings, or force them in user/overrides.lua.
hl.config({
  general = {
    allow_tearing = false,
    layout = "dwindle",
  },
  decoration = {
    rounding_power = 2,
    dim_special = 0.45,  -- dim the desktop behind the agent surface and scratchpad
    active_opacity = 1.0,
    inactive_opacity = 0.92,
    shadow = { enabled = true, range = 30, render_power = 4, offset = "0 5", color = "rgba(00000070)" },
    blur = { enabled = true, size = 6, vibrancy = 0.1696 },
  },
  animations = { enabled = true },
  dwindle = { preserve_split = true },
  misc = { disable_hyprland_logo = true, disable_splash_rendering = true, force_default_wallpaper = 0 },
})

-- Animations (springy, a bit snappier than stock)
hl.curve("easeOutQuint", { type = "bezier", points = { {0.23, 1}, {0.32, 1} } })
hl.curve("almostLinear", { type = "bezier", points = { {0.5, 0.5}, {0.75, 1} } })
hl.curve("quick", { type = "bezier", points = { {0.15, 0}, {0.1, 1} } })
hl.curve("linear", { type = "bezier", points = { {0, 0}, {1, 1} } })
hl.curve("easy", { type = "spring", mass = 1, stiffness = 238.1191, damping = 24.21279333 })
hl.animation({ leaf = "global", enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "border", enabled = true, speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows", enabled = true, speed = 4.79, spring = "easy" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 4.1, spring = "easy", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.49, bezier = "linear", style = "popin 87%" })
hl.animation({ leaf = "fade", enabled = true, speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers", enabled = true, speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 2.5, bezier = "easeOutQuint", style = "slide" })
