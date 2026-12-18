# ---- input.lua: natural scrolling (appended before the app-specific scroll block) ----
-- Natural scrolling for mouse and touchpad.
hl.config({
  input = {
    natural_scroll = true,
    touchpad = {
      natural_scroll = true,
    },
  },
})

# ---- hyprland.lua: 1Password tiles ----
-- Add any other personal Hyprland configuration below.
-- o.window("qemu", { workspace = "5" })

-- 1Password: Omarchy floats it by default; tile it instead.
o.window("^(1[pP]assword|com\\.onepassword\\.OnePassword)$", { tag = "-floating-window", tile = true })

# ---- bindings.lua: personal additions ----
o.bind("SUPER + ALT + C", "Cloudflare manager", "/home/hilaryho/.local/bin/cloudflare-manager-gui")
-- SUPER + W: close the tab in Chromium- and Firefox-based browsers (send CTRL + W),
-- otherwise close the window as Omarchy does by default.
local function close_browser_tab_or_window()
  local window = hl.get_active_window()
  local is_browser = (window and window.class or ""):lower() == "brave-origin"
  for _, tag in ipairs(window and window.tags or {}) do
    local name = tag:gsub("%*$", "")
    if name == "chromium-based-browser" or name == "firefox-based-browser" then
      is_browser = true
    end
  end
  if is_browser then
    hl.dispatch(hl.dsp.send_key_state({ mods = "CTRL", key = "W", state = "down" }))
    hl.timer(function()
      hl.dispatch(hl.dsp.send_key_state({ mods = "CTRL", key = "W", state = "up" }))
    end, { timeout = 50, type = "oneshot" })
    return
  end
  hl.dispatch(hl.dsp.window.close())
end

o.rebind("SUPER + W", "Close tab or window", close_browser_tab_or_window)
