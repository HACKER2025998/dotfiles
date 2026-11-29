-- No workspace rules are currently active; add them here with hl.workspace_rule().

-- Special workspaces (scratchpad, minimized): shown at ~80% of the screen.
-- Replaces the deprecated dwindle.special_scale_factor = 0.8.
hl.workspace_rule({ workspace = "s[true]", gaps_out = { top = 108, right = 192, bottom = 108, left = 192 } })

-- Workspace 1 holds the desktop widgets (quickshell/DesktopWidgets.qml): keep it
-- even when empty, so a swipe or Super+scroll can always come back to it.
hl.workspace_rule({ workspace = "1", persistent = true })

-- Workspaces 2 and 3 also exist from boot: Super+scroll, the bar scroll and
-- Super+./, only cycle through existing workspaces (e+1 / m+1), so with
-- workspace 1 alone they had nowhere to go.
hl.workspace_rule({ workspace = "2", persistent = true })
hl.workspace_rule({ workspace = "3", persistent = true })
