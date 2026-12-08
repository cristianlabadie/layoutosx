
-- layoutosx: perfiles de pantallas (https://github.com/cristianlabadie/layoutosx)
require("layoutosx").start({
  hotkeys = {
    toggle = { { "ctrl", "alt", "cmd" }, "L" }, -- alterna entre perfiles
    stand  = { { "ctrl", "alt", "cmd" }, "1" }, -- MacBook al lado del monitor
    mesa   = { { "ctrl", "alt", "cmd" }, "2" }, -- MacBook debajo del monitor
  },
  http = { enabled = true, port = 8765 },      -- para dispararlo desde el teléfono
})
