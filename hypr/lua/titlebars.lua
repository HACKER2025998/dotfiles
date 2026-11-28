-- Kitty title bar ( − □ × ) like on GNOME, via the hyprbars plugin.
-- Install: yay -S hyprland-plugin-hyprbars . Does nothing if the plugin is missing.
local candidates = {
    "/usr/lib/hyprland-plugins/hyprbars.so",
    "/usr/lib/hyprland-plugins/libhyprbars.so",
    "/usr/lib/hyprbars.so",
    "/usr/lib/libhyprbars.so",
}

local path
for _, p in ipairs(candidates) do
    local f = io.open(p, "r")
    if f then f:close(); path = p; break end
end
if not path then return end

hl.plugin.load(path)
if not (hl.plugin and hl.plugin.hyprbars) then return end

local bar = "rgb(2b2b2b)"
local fg = "rgb(e6e6e6)"
local window = [[window = "address:%WINDOW%"]]

hl.config({
    plugin = {
        hyprbars = {
            enabled = true,
            bar_height = 26,
            bar_color = bar,
            col = { text = fg },
            bar_text_font = "Sans Bold",
            bar_text_size = 11,
            bar_text_align = "left",
            bar_buttons_alignment = "right",
            bar_part_of_window = true,
            bar_precedence_over_border = true,
            bar_padding = 10,
            bar_button_padding = 8,
            icon_on_hover = false,
            on_double_click = "hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = \"maximized\", action = \"toggle\", " .. window .. " })'",
        },
    },
})

-- Title bar only on kitty.
hl.window_rule({ match = { class = "negative:kitty" }, ["hyprbars:no_bar"] = true })

for _, b in ipairs({
    { icon = "×", action = "hyprctl dispatch 'hl.dsp.window.close({ " .. window .. " })'" },
    { icon = "□", action = "hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = \"maximized\", action = \"toggle\", " .. window .. " })'" },
    { icon = "−", action = "hyprctl dispatch 'hl.dsp.window.move({ workspace = \"special:minimized\", " .. window .. " })'" },
}) do
    hl.plugin.hyprbars.add_button({ bg_color = bar, fg_color = fg, size = 18, icon = b.icon, action = b.action })
end
