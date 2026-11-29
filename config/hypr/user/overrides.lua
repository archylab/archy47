-- Loaded AFTER the dms/*.lua fragments, so anything here beats DMS Settings.
-- Keep this small: each line means that DMS Settings control stops doing anything.

hl.config({
  general = {
    -- Mouse: drag a window's border or the gap next to it to resize (DMS turns this off)
    resize_on_border = true,
  },
})
