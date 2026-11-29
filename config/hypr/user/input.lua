-- Keyboard, mouse, touchpad. (DMS Settings may also write dms/input.lua, which wins.)
hl.config({
  input = {
    kb_layout = "gb",
    follow_mouse = 1,   -- focus follows the pointer
    sensitivity = 0,
    touchpad = { natural_scroll = true },
  },
})

-- Touchpad: 3-finger swipe left/right switches workspace
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

-- Touchpad: 3-finger swipe up opens the workspace overview (same as Super+Tab:
-- see every workspace, drag windows between them, find a window); swipe down closes it.
hl.gesture({ fingers = 3, direction = "up", action = function()
  hl.dispatch(hl.dsp.exec_cmd("dms ipc call hypr openOverview"))
end })
hl.gesture({ fingers = 3, direction = "down", action = function()
  hl.dispatch(hl.dsp.exec_cmd("dms ipc call hypr closeOverview"))
end })
