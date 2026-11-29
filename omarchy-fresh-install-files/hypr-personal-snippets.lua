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

# ---- hyprland.lua: 1Password tiles, Fireflies starts minimized ----
-- Add any other personal Hyprland configuration below.
-- o.window("qemu", { workspace = "5" })

-- 1Password: Omarchy floats it by default; tile it instead.
o.window("^(1[pP]assword|com\\.onepassword\\.OnePassword)$", { tag = "-floating-window", tile = true })

-- Fireflies starts minimized (special workspace), see autostart.lua.
o.window({ class = "^Fireflies$" }, { workspace = "special silent" })

# ---- autostart.lua: Fireflies at login ----

-- Fireflies at login, kept in the hidden special workspace so the window starts minimized.
o.launch_on_start("/home/hilaryho/Applications/Fireflies.AppImage")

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

-- Fireflies dictation: hold Right Alt or Alt + Space to talk (push-to-talk).
-- Uses a copy of the helper bundled in the Fireflies AppImage; the app must be running.
o.bind_hold("ALT + Alt_R", "Start Fireflies dictation", "/home/hilaryho/.local/bin/fireflies-talk-keys --talk-start", "Stop Fireflies dictation", "/home/hilaryho/.local/bin/fireflies-talk-keys --talk-stop", { ignore_mods = true })
o.bind_hold("ALT + SPACE", "Start Fireflies dictation", "/home/hilaryho/.local/bin/fireflies-talk-keys --talk-start", "Stop Fireflies dictation", "/home/hilaryho/.local/bin/fireflies-talk-keys --talk-stop")
