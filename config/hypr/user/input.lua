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
