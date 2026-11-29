-- Programs started once when Hyprland starts (not on reload).
hl.on("hyprland.start", function()
  hl.exec_cmd("dbus-update-activation-environment --systemd --all")
  hl.exec_cmd("predarch-shell run")   -- the bar, launcher, notifications (Predarch Shell)
  hl.exec_cmd("predarch-session")   -- password dialogs, wallpapers (first login)
end)
