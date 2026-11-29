-- Programs started once when Hyprland starts (not on reload).
hl.on("hyprland.start", function()
  hl.exec_cmd("dbus-update-activation-environment --systemd --all")
  hl.exec_cmd("archy47-shell run")   -- the bar, launcher, notifications (Archy47 Shell)
  hl.exec_cmd("archy47-session")   -- password dialogs, wallpapers (first login)
end)
