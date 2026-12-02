-- Programs started once when Hyprland starts (not on reload).
hl.on("hyprland.start", function()
  hl.exec_cmd("dbus-update-activation-environment --systemd --all")
  hl.exec_cmd("archelon-shell run")   -- the bar, launcher, notifications (Archelon Shell)
  hl.exec_cmd("archelon-session")   -- password dialogs, wallpapers (first login)
end)
