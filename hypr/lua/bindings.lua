-- Active Hyprland keybinds. Dispatchers use the native Lua API.
-- Lab workspaces 5 (GNS3) and 6 (Packet Tracer): auto-float + cascade from the
-- start, with square frames (rule "float-square"), sub-windows included.
-- SUPER + ALT + F puts them back to tiling; once a lab workspace is empty again
-- it goes back to auto-float by itself.
local lab_workspaces = { [5] = true, [6] = true }
local allfloat_by_workspace = { [5] = true, [6] = true }
-- Workspaces where the cascade is on (labs by default, others with SUPER + ALT + F):
-- every new window opened there floats too and the pile is re-spread with it on top.
-- Outside the labs those windows (and their pop-ups) get the rounded "cascaded" frame.
local cascade_by_workspace = { [5] = true, [6] = true }
-- Windows that opened already floating (dialogs, pop-ups): never resized by the cascade.
local popup_windows = {}

-- pyprland scratchpads (SUPER + A dropdown terminal, class "main-dropterm"):
-- pypr moves them in and out of the current workspace on every toggle, so the
-- auto-float / cascade code must never touch them (it used to tile them).
local function is_scratchpad(window)
	local class = string.lower((window and window.class) or "")
	return class:match("dropterm$") ~= nil
end

local function apply_allfloat(window, workspace)
	local target = allfloat_by_workspace[workspace.id]
	if is_scratchpad(window) or target == nil or window.floating == target then
		return
	end
	hl.dispatch(hl.dsp.window.float({
		window = window,
		action = target and "enable" or "disable",
	}))
end

-- Windows / GNOME style: every window gets the same default size and they are
-- spread in a cascade over the whole usable screen, so a piece of each stays
-- visible (title bar + left edge). The active window ends on top, focused.
-- Where the cascade last put each window ({x, y, w, h}). A window whose geometry
-- no longer matches was moved or resized by hand: the cascade leaves it alone.
local cascade_placed = {}

local function remember_placement(address)
	local w = hl.get_window("address:" .. address)
	if w and w.at and w.size then
		cascade_placed[address] = { x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y }
	end
end

local function touched_by_hand(window)
	local p = cascade_placed[window.address]
	if not p or not window.at or not window.size then
		return false -- never placed by the cascade (e.g. moved in): joins the pile
	end
	local tol = 4
	return math.abs(window.at.x - p.x) > tol or math.abs(window.at.y - p.y) > tol
		or math.abs(window.size.x - p.w) > tol or math.abs(window.size.y - p.h) > tol
end

-- big_alone: a lone window gets the big centred size (false when hand-placed
-- windows are also on the workspace: the new one stays at the default size).
local function cascade_windows(windows, top_address, workspace_id, big_alone)
	if big_alone == nil then
		big_alone = true
	end
	local monitor = hl.get_active_monitor()
	if not monitor or not monitor.scale or monitor.scale <= 0 or #windows == 0 then
		return
	end
	local width, height = monitor.width, monitor.height
	if monitor.transform % 2 == 1 then
		width, height = height, width
	end
	local r = monitor.reserved
	local margin = 16
	local left = monitor.x + r.left + margin
	local top = monitor.y + r.top + margin
	width = width / monitor.scale - r.left - r.right - 2 * margin
	height = height / monitor.scale - r.top - r.bottom - 2 * margin

	local n = #windows
	local w, h = math.floor(width * 0.62), math.floor(height * 0.68)
	if n == 1 and big_alone then
		w, h = math.floor(width * 0.8), math.floor(height * 0.85)
	end
	local step_x = n > 1 and (width - w) / (n - 1) or 0
	local step_y = n > 1 and (height - h) / (n - 1) or 0

	-- Active (or given) window last so it lands on top of the pile.
	if not top_address then
		local active = hl.get_active_window()
		top_address = active and active.address
	end
	local ordered = {}
	for _, window in ipairs(windows) do
		if window.address ~= top_address then
			table.insert(ordered, window)
		end
	end
	for _, window in ipairs(windows) do
		if window.address == top_address then
			table.insert(ordered, window)
		end
	end

	for i, window in ipairs(ordered) do
		local target = "address:" .. window.address
		local x = math.floor(left + (i - 1) * step_x)
		local y = math.floor(top + (i - 1) * step_y)
		if n == 1 then
			x, y = math.floor(left + (width - w) / 2), math.floor(top + (height - h) / 2)
		end
		hl.dispatch(hl.dsp.window.resize({ window = target, x = w, y = h }))
		hl.dispatch(hl.dsp.window.move({ window = target, x = x, y = y }))
		hl.dispatch(hl.dsp.window.alter_zorder({ window = target, mode = "top" }))
		-- Same frame as SUPER + SHIFT + C (rule "cascade-glass" in rules.lua),
		-- except on the lab workspaces, which keep square corners.
		hl.dispatch(hl.dsp.window.tag({ window = target, tag = lab_workspaces[workspace_id] and "-cascaded" or "+cascaded" }))
		cascade_placed[window.address] = { x = x, y = y, w = w, h = h }
	end
	hl.dispatch(hl.dsp.focus({ window = "address:" .. ordered[#ordered].address }))
	-- Read back the real geometry once the apps have settled (some round their
	-- size), so they are not later mistaken for hand-resized windows.
	hl.timer(function()
		for _, window in ipairs(ordered) do
			remember_placement(window.address)
		end
	end, { timeout = 400, type = "oneshot" })
end
_G.cascade_placed = function() return cascade_placed end -- for testing

local function toggle_allfloat()
	local workspace = hl.get_active_workspace()
	if not workspace then
		return
	end
	local windows = {}
	for _, window in ipairs(hl.get_workspace_windows(workspace)) do
		if not is_scratchpad(window) then
			table.insert(windows, window)
		end
	end
	local target = false
	for _, window in ipairs(windows) do
		if not window.floating then
			target = true
			break
		end
	end
	allfloat_by_workspace[workspace.id] = target
	cascade_by_workspace[workspace.id] = target or nil
	for _, window in ipairs(windows) do
		apply_allfloat(window, workspace)
		if not target then
			hl.dispatch(hl.dsp.window.tag({ window = "address:" .. window.address, tag = "-cascaded" }))
		end
	end
	if target then
		cascade_windows(windows, nil, workspace.id)
	end
end
_G.allfloat_toggle = toggle_allfloat -- for testing: hyprctl eval 'allfloat_toggle()'

-- A new window on a cascade workspace: float it, then re-spread the whole pile
-- with it on top. Short delay so the app's own first size does not undo ours.
local function recascade_with(address, workspace_id)
	hl.timer(function()
		local window = hl.get_window("address:" .. address)
		if not cascade_by_workspace[workspace_id] or not window or not window.workspace
			or window.workspace.id ~= workspace_id then
			return
		end
		local active_ws = hl.get_active_workspace()
		if not active_ws or active_ws.id ~= workspace_id then
			return -- opened silently on a workspace we are not looking at
		end
		-- Windows moved/resized by hand keep their place; the untouched ones are
		-- re-spread together with the new one (which always gets the default size).
		local pile, kept = {}, 0
		for _, w in ipairs(hl.get_workspace_windows(workspace_id)) do
			if not popup_windows[w.address] and not w.pinned and not is_scratchpad(w) then
				if not w.floating then
					hl.dispatch(hl.dsp.window.float({ window = "address:" .. w.address, action = "enable" }))
				end
				if w.address ~= address and w.floating and touched_by_hand(w) then
					kept = kept + 1
				else
					table.insert(pile, w)
				end
			end
		end
		cascade_windows(pile, address, workspace_id, kept == 0)
	end, { timeout = 120, type = "oneshot" })
end

hl.on("window.open", function(window)
	local workspace = window.workspace
	if not workspace or is_scratchpad(window) then
		return
	end
	if window.floating then
		popup_windows[window.address] = true
	end
	apply_allfloat(window, workspace)
	if cascade_by_workspace[workspace.id] then
		if popup_windows[window.address] then
			-- Pop-ups/dialogs: not moved, but same frame as the pile around them.
			if not lab_workspaces[workspace.id] then
				hl.dispatch(hl.dsp.window.tag({ window = "address:" .. window.address, tag = "+cascaded" }))
			end
		else
			recascade_with(window.address, workspace.id)
		end
	end
end)

-- An empty lab workspace goes back to auto-float + cascade (undoes SUPER + ALT + F).
local function reset_empty_labs()
	hl.timer(function()
		for id in pairs(lab_workspaces) do
			local ok, windows = pcall(hl.get_workspace_windows, id)
			if not ok or not windows or #windows == 0 then
				allfloat_by_workspace[id] = true
				cascade_by_workspace[id] = true
			end
		end
	end, { timeout = 100, type = "oneshot" })
end

hl.on("window.destroy", function(window)
	popup_windows[window.address] = nil
	cascade_placed[window.address] = nil
	reset_empty_labs()
end)
_G.cascade_state = function() return cascade_by_workspace end -- for testing

hl.on("window.move_to_workspace", function(window, workspace)
	if workspace and not is_scratchpad(window) then
		apply_allfloat(window, workspace)
		-- The "cascaded" tag stays: a window moved to another workspace keeps its
		-- rounded frame as long as it floats (rule "cascade-glass" needs float).
		-- Except into a lab workspace: square corners there.
		if lab_workspaces[workspace.id] then
			hl.dispatch(hl.dsp.window.tag({ window = "address:" .. window.address, tag = "-cascaded" }))
		end
		reset_empty_labs()
	end
end)
hl.bind("CTRL + ALT + Delete", hl.dsp.exit(), { description = "Session: Exit Hyprland" })
hl.bind("SUPER + Q", hl.dsp.window.close(), { description = "Windows: Close window" })
hl.bind("ALT + F4", hl.dsp.window.close(), { description = "Windows: Close window" })
hl.bind("SUPER + F", hl.dsp.window.fullscreen(), { description = "Windows: Fullscreen" })
hl.bind("SUPER + SHIFT + K", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/KillActiveProcess.sh"), { description = "Windows: Kill the window's process" })
hl.bind("SUPER + SHIFT + F", hl.dsp.window.float({ action = "toggle" }), { description = "Windows: Toggle floating" })
hl.bind("SUPER + ALT + F", function()
	toggle_allfloat()
end, { description = "Windows: Float all windows in workspace" })
hl.bind("SUPER + CTRL + L", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/LockScreen.sh"), { description = "Session: Lock screen" })
hl.bind("CTRL + ALT + P", hl.dsp.exec_cmd("qs -p $HOME/.config/quickshell ipc call power toggle"), { description = "Session: Power menu" })
hl.bind("SUPER + F1", hl.dsp.exec_cmd("qs -p $HOME/.config/quickshell ipc call keybinds toggle"), { description = "Panels: Keybind cheat sheet" })
hl.bind("SUPER + ALT + R", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/Refresh.sh"), { description = "Appearance: Refresh bars and menus" })
hl.bind("SUPER + M", hl.dsp.exec_cmd("qs -p $HOME/.config/quickshell ipc call emoji toggle"), { description = "Panels: Emoji picker" })
hl.bind("ALT + SPACE", hl.dsp.exec_cmd("qs -p $HOME/.config/quickshell ipc call websearch toggle"), { description = "Panels: Web search" })
hl.bind("SUPER + SHIFT + B", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/ChangeBlur.sh"), { description = "Appearance: Toggle blur strength" })
hl.bind("SUPER + SHIFT + G", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/GameMode.sh"), { description = "Appearance: Toggle game mode" })
hl.bind("SUPER + ALT + L", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/ChangeLayout.sh"), { description = "Layout: Switch dwindle / master layout" })
hl.bind("SUPER + V", hl.dsp.exec_cmd("qs -p $HOME/.config/quickshell ipc call clipboard toggle"), { description = "Panels: Clipboard history" })
hl.bind("CTRL + ALT + W", hl.dsp.exec_cmd("$HOME/.config/hypr/UserScripts/WallpaperRandom.sh"), { description = "Appearance: Random wallpaper" })
hl.bind("SUPER + CTRL + D", hl.dsp.layout("removemaster"), { description = "Layout: Remove from master" })
hl.bind("SUPER + J", hl.dsp.layout("cyclenext"), { description = "Layout: Focus next in layout" })
hl.bind("SUPER + P", hl.dsp.window.pseudo(), { description = "Layout: Toggle pseudo-tiling" })
hl.bind("SUPER + CTRL + Return", hl.dsp.layout("swapwithmaster"), { description = "Layout: Swap with master" })
-- Rearrange tiles on the current workspace: windows trade places and sizes, everything stays tiled.
hl.bind("SUPER + code:35", hl.dsp.layout("rollnext"), { description = "Layout: Rotate windows forward" })
hl.bind("SUPER + code:34", hl.dsp.layout("rollprev"), { description = "Layout: Rotate windows back" })
hl.bind("SUPER + S", hl.dsp.layout("swapwithmaster"), { description = "Layout: Move focused window to the big slot" })
hl.bind("SUPER + SPACE", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/KbLayoutToggle.sh"), { description = "System: Switch keyboard FR / EN" })
hl.bind("SUPER + SHIFT + SPACE", hl.dsp.layout("orientationnext"), { description = "Layout: Flip arrangement (big slot left, top, right, bottom, center)" })
hl.bind("SUPER + CTRL + SPACE", hl.dsp.layout("orientationprev"), { description = "Layout: Flip arrangement back" })
hl.bind("SUPER + G", hl.dsp.group.toggle(), { description = "Layout: Toggle window group" })
hl.bind("SUPER + SHIFT + tab", hl.dsp.group.next(), { description = "Layout: Next window in group" })
hl.bind("ALT + Tab", hl.dsp.window.cycle_next(), { description = "Windows: Cycle to next window" })
hl.bind("ALT + Tab", hl.dsp.window.alter_zorder({ mode = "top" }), { description = "Windows: Bring window to top" })
hl.bind(
	"XF86AudioRaiseVolume",
	hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/Volume.sh --inc"),
	{ locked = true, repeating = true, description = "Media: Volume up" }
)
hl.bind(
	"XF86AudioLowerVolume",
	hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/Volume.sh --dec"),
	{ locked = true, repeating = true, description = "Media: Volume down" }
)
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/Volume.sh --toggle-mic"), { locked = true, description = "Media: Mute microphone" })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/Volume.sh --toggle"), { locked = true, description = "Media: Mute" })
-- The sleep key is handled by logind (suspend, then hibernate); it leaves the power button to us.
hl.bind("XF86PowerOff", hl.dsp.exec_cmd("qs ipc call power toggle"), { description = "Session: Power menu" })
hl.bind("XF86RFKill", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/AirplaneMode.sh"), { locked = true, description = "System: Airplane mode" })
-- XKB has separate Play and Pause keysyms; there is no AudioPlayPause keysym.
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/MediaCtrl.sh --pause"), { locked = true, description = "Media: Play / pause" })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/MediaCtrl.sh --pause"), { locked = true, description = "Media: Play / pause" })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/MediaCtrl.sh --nxt"), { locked = true, description = "Media: Next track" })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/MediaCtrl.sh --prv"), { locked = true, description = "Media: Previous track" })
hl.bind("XF86AudioStop", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/MediaCtrl.sh --stop"), { locked = true, description = "Media: Stop" })
hl.bind("SUPER + Print", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/ScreenShot.sh --now"), { description = "Screenshots: Full screen" })
hl.bind("SUPER + R", hl.dsp.global("moodcq:mcq-screenshot"), { description = "Screenshots: Capture and ask" })
hl.bind("SUPER + SHIFT + Print", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/ScreenShot.sh --area"), { description = "Screenshots: Select area" })
hl.bind("SUPER + CTRL + Print", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/ScreenShot.sh --in5"), { description = "Screenshots: In 5 seconds" })
hl.bind("SUPER + CTRL + SHIFT + Print", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/ScreenShot.sh --in10"), { description = "Screenshots: In 10 seconds" })
hl.bind("ALT + Print", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/ScreenShot.sh --active"), { description = "Screenshots: Active window" })
hl.bind("SUPER + SHIFT + S", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/ScreenShot.sh --swappy"), { description = "Screenshots: Select area and edit" })
hl.bind("SUPER + ALT + S", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/ScreenRecord.sh"), { description = "Screen recording: Start (click a screen or drag an area) / stop" })
hl.bind("SUPER + SHIFT + left", hl.dsp.window.resize({ x = -50, y = 0, relative = true }), { repeating = true, description = "Windows: Shrink width" })
hl.bind("SUPER + SHIFT + right", hl.dsp.window.resize({ x = 50, y = 0, relative = true }), { repeating = true, description = "Windows: Grow width" })
hl.bind("SUPER + SHIFT + up", hl.dsp.window.resize({ x = 0, y = -50, relative = true }), { repeating = true, description = "Windows: Shrink height" })
hl.bind("SUPER + SHIFT + down", hl.dsp.window.resize({ x = 0, y = 50, relative = true }), { repeating = true, description = "Windows: Grow height" })
hl.bind("SUPER + CTRL + left", hl.dsp.window.move({ direction = "l" }), { description = "Windows: Move window left" })
hl.bind("SUPER + CTRL + right", hl.dsp.window.move({ direction = "r" }), { description = "Windows: Move window right" })
hl.bind("SUPER + CTRL + up", hl.dsp.window.move({ direction = "u" }), { description = "Windows: Move window up" })
hl.bind("SUPER + CTRL + down", hl.dsp.window.move({ direction = "d" }), { description = "Windows: Move window down" })
hl.bind("SUPER + left", hl.dsp.focus({ direction = "l" }), { description = "Windows: Focus left" })
hl.bind("SUPER + right", hl.dsp.focus({ direction = "r" }), { description = "Windows: Focus right" })
hl.bind("SUPER + up", hl.dsp.focus({ direction = "u" }), { description = "Windows: Focus up" })
hl.bind("SUPER + down", hl.dsp.focus({ direction = "d" }), { description = "Windows: Focus down" })
hl.bind("SUPER + tab", hl.dsp.focus({ workspace = "m+1" }), { description = "Workspaces: Next workspace on monitor" })
hl.bind("SUPER + SHIFT + tab", hl.dsp.focus({ workspace = "m-1" }), { description = "Workspaces: Previous workspace on monitor" })
hl.bind("SUPER + SHIFT + U", hl.dsp.window.move({ workspace = "special", follow = true }), { description = "Workspaces: Move window to special workspace" })
hl.bind("SUPER + U", hl.dsp.workspace.toggle_special(""), { description = "Workspaces: Toggle special workspace" })
hl.bind("SUPER + code:10", hl.dsp.focus({ workspace = "1" }), { description = "Workspaces: Go to workspace 1" })
hl.bind("SUPER + code:11", hl.dsp.focus({ workspace = "2" }), { description = "Workspaces: Go to workspace 2" })
hl.bind("SUPER + code:12", hl.dsp.focus({ workspace = "3" }), { description = "Workspaces: Go to workspace 3" })
hl.bind("SUPER + code:13", hl.dsp.focus({ workspace = "4" }), { description = "Workspaces: Go to workspace 4" })
hl.bind("SUPER + code:14", hl.dsp.focus({ workspace = "5" }), { description = "Workspaces: Go to workspace 5" })
hl.bind("SUPER + code:15", hl.dsp.focus({ workspace = "6" }), { description = "Workspaces: Go to workspace 6" })
hl.bind("SUPER + code:16", hl.dsp.focus({ workspace = "7" }), { description = "Workspaces: Go to workspace 7" })
hl.bind("SUPER + code:17", hl.dsp.focus({ workspace = "8" }), { description = "Workspaces: Go to workspace 8" })
hl.bind("SUPER + code:18", hl.dsp.focus({ workspace = "9" }), { description = "Workspaces: Go to workspace 9" })
hl.bind("SUPER + code:19", hl.dsp.focus({ workspace = "10" }), { description = "Workspaces: Go to workspace 10" })
hl.bind("SUPER + SHIFT + code:10", hl.dsp.window.move({ workspace = "1", follow = true }), { description = "Workspaces: Move window to workspace 1" })
hl.bind("SUPER + SHIFT + code:11", hl.dsp.window.move({ workspace = "2", follow = true }), { description = "Workspaces: Move window to workspace 2" })
hl.bind("SUPER + SHIFT + code:12", hl.dsp.window.move({ workspace = "3", follow = true }), { description = "Workspaces: Move window to workspace 3" })
hl.bind("SUPER + SHIFT + code:13", hl.dsp.window.move({ workspace = "4", follow = true }), { description = "Workspaces: Move window to workspace 4" })
hl.bind("SUPER + SHIFT + code:14", hl.dsp.window.move({ workspace = "5", follow = true }), { description = "Workspaces: Move window to workspace 5" })
hl.bind("SUPER + SHIFT + code:15", hl.dsp.window.move({ workspace = "6", follow = true }), { description = "Workspaces: Move window to workspace 6" })
hl.bind("SUPER + SHIFT + code:16", hl.dsp.window.move({ workspace = "7", follow = true }), { description = "Workspaces: Move window to workspace 7" })
hl.bind("SUPER + SHIFT + code:17", hl.dsp.window.move({ workspace = "8", follow = true }), { description = "Workspaces: Move window to workspace 8" })
hl.bind("SUPER + SHIFT + code:18", hl.dsp.window.move({ workspace = "9", follow = true }), { description = "Workspaces: Move window to workspace 9" })
hl.bind("SUPER + SHIFT + code:19", hl.dsp.window.move({ workspace = "10", follow = true }), { description = "Workspaces: Move window to workspace 10" })
hl.bind("SUPER + SHIFT + code:34", hl.dsp.window.move({ workspace = "r-1", follow = true }), { description = "Workspaces: Move window to previous workspace" })
hl.bind("SUPER + SHIFT + code:35", hl.dsp.window.move({ workspace = "r+1", follow = true }), { description = "Workspaces: Move window to next workspace" })
hl.bind("SUPER + CTRL + code:10", hl.dsp.window.move({ workspace = "1", follow = false }), { description = "Workspaces: Send window, stay here, to workspace 1" })
hl.bind("SUPER + CTRL + code:11", hl.dsp.window.move({ workspace = "2", follow = false }), { description = "Workspaces: Send window, stay here, to workspace 2" })
hl.bind("SUPER + CTRL + code:12", hl.dsp.window.move({ workspace = "3", follow = false }), { description = "Workspaces: Send window, stay here, to workspace 3" })
hl.bind("SUPER + CTRL + code:13", hl.dsp.window.move({ workspace = "4", follow = false }), { description = "Workspaces: Send window, stay here, to workspace 4" })
hl.bind("SUPER + CTRL + code:14", hl.dsp.window.move({ workspace = "5", follow = false }), { description = "Workspaces: Send window, stay here, to workspace 5" })
hl.bind("SUPER + CTRL + code:15", hl.dsp.window.move({ workspace = "6", follow = false }), { description = "Workspaces: Send window, stay here, to workspace 6" })
hl.bind("SUPER + CTRL + code:16", hl.dsp.window.move({ workspace = "7", follow = false }), { description = "Workspaces: Send window, stay here, to workspace 7" })
hl.bind("SUPER + CTRL + code:17", hl.dsp.window.move({ workspace = "8", follow = false }), { description = "Workspaces: Send window, stay here, to workspace 8" })
hl.bind("SUPER + CTRL + code:18", hl.dsp.window.move({ workspace = "9", follow = false }), { description = "Workspaces: Send window, stay here, to workspace 9" })
hl.bind("SUPER + CTRL + code:19", hl.dsp.window.move({ workspace = "10", follow = false }), { description = "Workspaces: Send window, stay here, to workspace 10" })
hl.bind("SUPER + CTRL + code:34", hl.dsp.window.move({ workspace = "r-1", follow = false }), { description = "Workspaces: Send window to previous, stay here" })
hl.bind("SUPER + CTRL + code:35", hl.dsp.window.move({ workspace = "r+1", follow = false }), { description = "Workspaces: Send window to next, stay here" })
hl.bind("SUPER + mouse_down", hl.dsp.focus({ workspace = "e+1" }), { description = "Workspaces: Next used workspace" })
hl.bind("SUPER + mouse_up", hl.dsp.focus({ workspace = "e-1" }), { description = "Workspaces: Previous used workspace" })
hl.bind("SUPER + period", hl.dsp.focus({ workspace = "e+1" }), { description = "Workspaces: Next used workspace" })
hl.bind("SUPER + comma", hl.dsp.focus({ workspace = "e-1" }), { description = "Workspaces: Previous used workspace" })
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true, description = "Windows: Drag window" })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Windows: Resize window" })

-- SUPER + drag a window against the left/right screen edge: after a short pause
-- there the window goes to the previous/next workspace and the view follows it.
-- Keep holding at the edge to keep going. The timer only runs during a SUPER drag.
local edge = { timer = nil, side = 0, held = 0 }
local EDGE_PX, EDGE_TICK, EDGE_DWELL, EDGE_REPEAT = 3, 50, 350, 750

local function edge_stop()
	if edge.timer then
		edge.timer:set_enabled(false)
	end
	edge.side, edge.held = 0, 0
end

local function edge_tick()
	if not (hl.is_key_down("Super_L") or hl.is_key_down("Super_R")) then
		return edge_stop()
	end
	local c, m = hl.get_cursor_pos(), hl.get_monitor_at_cursor()
	if not c or not m or not m.scale or m.scale <= 0 then
		return
	end
	local width = (m.transform % 2 == 1 and m.height or m.width) / m.scale
	local side = 0
	if c.x <= m.x + EDGE_PX then
		side = -1
	elseif c.x >= m.x + width - 1 - EDGE_PX then
		side = 1
	end
	if side ~= edge.side then
		edge.side, edge.held = side, 0
		return
	end
	if side == 0 then
		return
	end
	edge.held = edge.held + EDGE_TICK
	if edge.held < EDGE_DWELL then
		return
	end
	edge.held = EDGE_DWELL - EDGE_REPEAT -- next flip after EDGE_REPEAT ms more at the edge
	local ws, win = hl.get_active_workspace(), hl.get_active_window()
	if not ws or not win or ws.special or (side < 0 and (ws.id or 1) <= 1) then
		return
	end
	hl.dispatch(hl.dsp.window.move({
		window = "address:" .. win.address,
		workspace = side > 0 and "r+1" or "r-1",
		follow = true,
	}))
end

hl.bind("SUPER + mouse:272", function()
	edge.side, edge.held = 0, 0
	if edge.timer then
		edge.timer:set_enabled(true)
	else
		edge.timer = hl.timer(edge_tick, { timeout = EDGE_TICK, type = "repeat" })
	end
end, { non_consuming = true, description = "Windows: Drag to a screen edge to change workspace" })
hl.bind("mouse:272", edge_stop, { release = true, non_consuming = true, ignore_mods = true, transparent = true })
hl.bind("SUPER + CTRL + ALT + Right", hl.dsp.window.move({ workspace = "r+1", follow = true }), { description = "Workspaces: Move window to next workspace" })
hl.bind("SUPER + CTRL + ALT + Left", hl.dsp.window.move({ workspace = "r-1", follow = true }), { description = "Workspaces: Move window to previous workspace" })
hl.bind("SUPER + CTRL + n", hl.dsp.window.move({ workspace = "r+1", follow = true }), { description = "Workspaces: Move window to next workspace" })
hl.bind("SUPER + CTRL + p", hl.dsp.window.move({ workspace = "r-1", follow = true }), { description = "Workspaces: Move window to previous workspace" })
hl.bind("SUPER + h", hl.dsp.focus({ workspace = "r-1" }), { description = "Workspaces: Previous workspace" })
hl.bind("SUPER + l", hl.dsp.focus({ workspace = "r+1" }), { description = "Workspaces: Next workspace" })
hl.bind("SUPER + D", hl.dsp.global("quickshell:launcher"), { description = "Panels: App launcher" })
hl.bind("SUPER + SHIFT + T", hl.dsp.global("quickshell:themes"), { description = "Panels: Theme picker" })
hl.bind("SUPER + SHIFT + M", hl.dsp.exec_cmd("qs ipc call music toggle"), { description = "Panels: Music" })
hl.bind("SUPER + ALT + M", hl.dsp.exec_cmd("qs ipc call monitors toggle"), { description = "Panels: Monitor layout" })
hl.bind("SUPER + W", hl.dsp.exec_cmd("qs ipc call wallpaper toggle"), { description = "Panels: Wallpaper picker" })
-- Focus or launch: an app key jumps to that app if it is open anywhere, and opens it if not.
-- Pressed again while the app is focused, it cycles through that app's other windows.
-- SUPER + CTRL + the same key always opens a new window.
local function focus_or_launch(classes, cmd)
    return function()
        local matches = {}
        for _, w in ipairs(hl.get_windows()) do
            local class, initial = string.lower(w.class or ""), string.lower(w.initial_class or "")
            for _, want in ipairs(classes) do
                if class == want or initial == want then
                    table.insert(matches, w)
                    break
                end
            end
        end
        if #matches == 0 then
            hl.dispatch(hl.dsp.exec_cmd(cmd))
            return
        end
        -- focus_history_id 0 is the most recently focused window
        table.sort(matches, function(a, b) return a.focus_history_id < b.focus_history_id end)
        local target = matches[1]
        if target.active and #matches > 1 then target = matches[#matches] end
        hl.dispatch(hl.dsp.focus({ window = target }))
    end
end

hl.bind("SUPER + O", focus_or_launch({ "obsidian", "md.obsidian.obsidian" }, "obsidian"), { description = "Apps: Obsidian (focus or open)" })
hl.bind("SUPER + CTRL + O", hl.dsp.exec_cmd("obsidian"), { description = "Apps: New Obsidian window" })
hl.bind("SUPER + Return", hl.dsp.exec_cmd("kitty"), { description = "Apps: Terminal" })
hl.bind("SUPER + K", focus_or_launch({ "kitty-super-k" }, "kitty --class kitty-super-k --start-as=normal -o remember_window_size=no"), { description = "Apps: Tiled terminal (focus or open)" })
hl.bind("SUPER + CTRL + K", hl.dsp.exec_cmd("kitty --class kitty-super-k --start-as=normal -o remember_window_size=no"), { description = "Apps: New tiled terminal" })
hl.bind("SUPER + T", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/launch_kitty_tmux_nvim.sh"), { description = "Apps: Neovim in tmux" })
hl.bind("SUPER + E", focus_or_launch({ "org.kde.dolphin", "dolphin" }, "dolphin"), { description = "Apps: File manager (focus or open)" })
hl.bind("SUPER + CTRL + E", hl.dsp.exec_cmd("dolphin"), { description = "Apps: New file manager window" })
hl.bind("XF86Calculator", hl.dsp.exec_cmd("qalculate-gtk"), { description = "Apps: Calculator" })
hl.bind("SUPER + SHIFT + Return", hl.dsp.exec_cmd("pypr toggle term"), { description = "Apps: Dropdown terminal" })
hl.bind("SUPER + B", focus_or_launch({ "zen" }, "zen-browser"), { description = "Apps: Browser (focus or open)" })
hl.bind("SUPER + CTRL + B", hl.dsp.exec_cmd("zen-browser"), { description = "Apps: New Browser window" })
hl.bind("SUPER + ALT + C", hl.dsp.exec_cmd("hyprpicker -a"), { description = "Apps: Color picker" })
hl.bind("SUPER + SHIFT + P", hl.dsp.exec_cmd("qs ipc call monitors toggle"), { description = "Panels: Projection (clone / extend / external only)" })
hl.bind("SUPER + SHIFT + I", hl.dsp.exec_cmd("qs ipc call install toggle"), { description = "Panels: Install / remove packages" })
hl.bind("SUPER + SHIFT + A", hl.dsp.exec_cmd("qs ipc call overview toggle"), { description = "Panels: Overview of workspaces and windows (click, search, drag to move)" })
hl.bind("SUPER + SHIFT + D", hl.dsp.exec_cmd("qs ipc call dock toggle"), { description = "Panels: Show / hide the dock (macOS style, auto-hides when a window reaches it)" })
hl.bind("SUPER + I", hl.dsp.exec_cmd("qs ipc call sysinfo toggle"), { description = "Panels: System dashboard (IP, CPU, RAM, disks, screens)" })
hl.bind("SUPER + SHIFT + O", hl.dsp.exec_cmd("$HOME/.config/hypr/UserScripts/ZshChangeTheme.sh"), { description = "Apps: Change zsh theme" })
hl.bind("SUPER + SHIFT + W", hl.dsp.exec_cmd("$HOME/.config/hypr/UserScripts/WallpaperEffects.sh"), { description = "Appearance: Wallpaper effects" })
-- SUPER + SHIFT + C: float the active window at 80% of the usable screen (10% margin all
-- round), centered. Press again on the same window to put it back exactly as it was
-- (tiled again, or its previous floating size and position).
local centered_saved = {}

hl.on("window.destroy", function(window)
	if window and window.address then
		centered_saved[window.address] = nil
	end
end)

local function center_toggle()
	local window = hl.get_active_window()
	if not window then
		return
	end
	local target = "address:" .. window.address
	local saved = centered_saved[window.address]

	if saved and window.floating then
		centered_saved[window.address] = nil
		hl.dispatch(hl.dsp.window.tag({ window = target, tag = "-centered" }))
		if not saved.floating then
			hl.dispatch(hl.dsp.window.float({ window = target, action = "disable" }))
		else
			hl.dispatch(hl.dsp.window.resize({ window = target, x = saved.w, y = saved.h }))
			hl.dispatch(hl.dsp.window.move({ window = target, x = saved.x, y = saved.y }))
		end
		return
	end

	local monitor = hl.get_active_monitor()
	if not monitor or not monitor.scale or monitor.scale <= 0 then
		return
	end
	local width, height = monitor.width, monitor.height
	if monitor.transform % 2 == 1 then
		width, height = height, width
	end
	local r = monitor.reserved
	width = width / monitor.scale - r.left - r.right
	height = height / monitor.scale - r.top - r.bottom

	centered_saved[window.address] = {
		floating = window.floating,
		w = window.size.x, h = window.size.y,
		x = window.at.x, y = window.at.y,
	}
	if not window.floating then
		hl.dispatch(hl.dsp.window.float({ window = target, action = "enable" }))
	end
	hl.dispatch(hl.dsp.window.resize({ window = target, x = math.floor(width * 0.8), y = math.floor(height * 0.8) }))
	hl.dispatch(hl.dsp.window.center({ window = target }))
	-- Panel-style frame (rule "centered-glass" in rules.lua).
	hl.dispatch(hl.dsp.window.tag({ window = target, tag = "+centered" }))
end
_G.center_toggle = center_toggle -- for testing: hyprctl eval 'center_toggle()'
hl.bind("SUPER + SHIFT + C", center_toggle, { description = "Windows: Center with a wide margin (press again to restore)" })
hl.bind("SUPER + C", focus_or_launch({ "code", "code-oss", "com.microsoft.vscode" }, "code"), { description = "Apps: VS Code (focus or open)" })
hl.bind("SUPER + CTRL + C", hl.dsp.exec_cmd("code"), { description = "Apps: New VS Code window" })
hl.bind("ALT + R", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/ToggleBlueLight.sh"), { description = "System: Toggle blue light filter" })
hl.bind("SUPER + Y", hl.dsp.exec_cmd("$HOME/.config/quickshell/scripts/ytdl.sh"), { description = "Apps: yt-dlp music downloader" })
hl.bind("SUPER + SHIFT + R", hl.dsp.exec_cmd("$HOME/.config/quickshell/scripts/lecture.sh"), { description = "Apps: Lecture notes (record a class, AI writes the .md) / stop" })
hl.bind("SUPER + CTRL + S", hl.dsp.exec_cmd("$HOME/.config/quickshell/scripts/hyprsettings.sh"), { description = "Apps: Réglages (HyprSettingsLatto)" })
hl.bind("SUPER + ALT + Y", hl.dsp.exec_cmd("$HOME/.config/hypr/UserScripts/toggle_pointers.sh"), { description = "System: Toggle pointer" })
hl.bind(
	"XF86KbdBrightnessDown",
	hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/BrightnessKbd.sh --dec"),
	{ repeating = true, description = "System: Keyboard brightness down" }
)
hl.bind(
	"XF86KbdBrightnessUp",
	hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/BrightnessKbd.sh --inc"),
	{ repeating = true, description = "System: Keyboard brightness up" }
)
hl.bind(
	"XF86MonBrightnessDown",
	hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/Brightness.sh --dec"),
	{ repeating = true, description = "System: Screen brightness down" }
)
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/Brightness.sh --inc"), { repeating = true, description = "System: Screen brightness up" })
hl.bind("XF86TouchpadToggle", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/TouchPad.sh"), { description = "System: Toggle touchpad" })
hl.bind("SUPER + F6", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/ScreenShot.sh --now"), { description = "Screenshots: Full screen" })
hl.bind("SUPER + SHIFT + F6", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/ScreenShot.sh --area"), { description = "Screenshots: Select area" })
hl.bind("SUPER + CTRL + F6", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/ScreenShot.sh --in5"), { description = "Screenshots: In 5 seconds" })
hl.bind("SUPER + ALT + F6", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/ScreenShot.sh --in10"), { description = "Screenshots: In 10 seconds" })
hl.bind("ALT + F6", hl.dsp.exec_cmd("$HOME/.config/hypr/scripts/ScreenShot.sh --active"), { description = "Screenshots: Active window" })
hl.bind("SUPER + A", hl.dsp.exec_cmd("pypr-client toggle term"), { description = "Apps: Dropdown terminal" })
hl.bind("SUPER + N", hl.dsp.exec_cmd("pypr toggle_special minimized"), { description = "Windows: Minimize / restore window" })
hl.bind("SUPER + SHIFT + N", hl.dsp.workspace.toggle_special("minimized"), { description = "Windows: Show minimized windows" })
hl.bind("SUPER + SHIFT + Z", hl.dsp.exec_cmd("pypr zoom ++0.5"), { description = "System: Zoom in" })
hl.bind("SUPER + Z", hl.dsp.exec_cmd("pypr zoom"), { description = "System: Toggle zoom" })
hl.bind("SUPER + ALT + N", hl.dsp.exec_cmd("$HOME/.local/bin/latto dnd"), { description = "System: Do not disturb" })
