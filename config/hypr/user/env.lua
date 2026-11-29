-- Environment variables.
-- GPUs: AQ_DRM_DEVICES (Intel iGPU first, NVIDIA second for HDMI) is set by
-- /usr/local/bin/hypr-session only on the real laptop, so this config also runs in a VM.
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
