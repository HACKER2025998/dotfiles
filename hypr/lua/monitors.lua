-- Base monitor configuration (generic: works on any screen).
hl.monitor({
    output = "",
    mode = "preferred",
    position = "auto",
    scale = 1,
})

-- The monitor profile picker writes the selected Lua profile here.
local active_profile = (os.getenv("HOME") or "") .. "/.config/hypr/lua/active_monitor_profile.lua"
local active_chunk = loadfile(active_profile)
if active_chunk then active_chunk() end
