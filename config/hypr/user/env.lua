-- Environment variables.
-- GPUs: Hyprland picks them (AQ_DRM_DEVICES, set before it starts, overrides that).
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")   -- qt6ct reads the DMS colour scheme
hl.env("QT_QPA_PLATFORMTHEME_QT6", "qt6ct")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- Monitors: prefer DMS Settings > Displays (writes dms/outputs.lua).
-- This catch-all only applies to outputs DMS hasn't configured.
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

-- VM: the virtual GPU has no hardware cursor (set by hypr-session)
if os.getenv("HYPRLAND_NO_HW_CURSOR") then
  hl.config({ cursor = { no_hardware_cursors = true } })
end

-- X11 apps (Steam) under fractional scaling: Hyprland would stretch them up (blurry).
-- Render them at native resolution instead; harmless at scale 1 (VMs, external screens).
hl.config({ xwayland = { force_zero_scaling = true } })
