-- Lua entry point for Hyprland 0.55+.
-- The previous hyprland.conf tree is backed up at ~/.local/share/hypr-config-backups/pre-lua-20261102.
require("lua.environment")
require("lua.settings")
require("lua.monitors")
require("lua.monitor_mode")
require("lua.laptops")
require("lua.rules")
require("lua.workspaces")
require("lua.bindings")
-- Keybinds added or changed in Réglages (HyprSettingsLatto).
local user_binds = loadfile((os.getenv("HOME") or "") .. "/.config/hypr/lua/user_binds.lua")
if user_binds then user_binds() end
require("lua.startup")
require("lua.titlebars")
