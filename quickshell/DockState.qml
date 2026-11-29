pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

// Shared state of the macOS-style dock (Dock.qml, one per screen): whether it
// is on, the pinned apps, and the windows Hyprland has open, grouped by app.
// Settings live in ~/.config/quickshell/dock.json: { "enabled": bool, "pinned": [desktop ids] }.
Singleton {
    id: ds

    property bool enabled: true
    property var pinned: ["org.kde.dolphin", "zen", "kitty", "code", "obsidian", "discord", "spotify"]
    property bool loaded: false

    // Raw Hyprland state.
    property var clients: []
    property var monitors: []
    property string activeAddress: ""

    // App key -> its windows, most recently focused first. Reassigned only when it changes.
    property var windowsByKey: ({})
    // The dock's items, with stable object identity so delegates survive refreshes.
    property var items: []

    readonly property int entryCount: DesktopEntries.applications.values.length
    // Icons and names may change with the desktop entries.
    onEntryCountChanged: { keyCache = ({}); cache = ({}); rebuild() }
    // Pinning changes which entry claims a window class.
    onPinnedChanged: { keyCache = ({}); rebuild(); soon.restart() }

    function toggle() { enabled = !enabled; save() }

    function isPinned(id) { return pinned.indexOf(id) >= 0 }
    function pin(id) { if (!id || isPinned(id)) return; pinned = pinned.concat([id]); save() }
    function unpin(id) { pinned = pinned.filter(p => p !== id); save() }

    // ---- persistence -------------------------------------------------------

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.config/quickshell/dock.json"
        printErrors: false
        onLoaded: {
            try {
                var d = JSON.parse(text())
                if (typeof d.enabled === "boolean") ds.enabled = d.enabled
                if (Array.isArray(d.pinned)) ds.pinned = d.pinned
            } catch (e) { console.warn("dock: bad dock.json", e) }
            ds.loaded = true
        }
        onLoadFailed: { ds.loaded = true; ds.save() }
    }

    function save() {
        file.setText(JSON.stringify({ enabled: enabled, pinned: pinned }, null, 2) + "\n")
    }

    // ---- Hyprland state ----------------------------------------------------

    function refresh() { if (!loader.running) loader.running = true }

    Process {
        id: loader
        command: ["sh", "-c", "printf '{\"c\":%s,\"m\":%s}' \"$(hyprctl clients -j)\" \"$(hyprctl monitors -j)\""]
        stdout: StdioCollector { onStreamFinished: ds.ingest(text) }
    }

    // Events Hyprland sends right away; resizing with the mouse sends none, so a slow poll covers it.
    Timer { id: soon; interval: 40; onTriggered: ds.refresh() }
    Timer { interval: 700; repeat: true; running: ds.enabled; onTriggered: ds.refresh() }
    Component.onCompleted: refresh()

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            var n = event.name
            if (n === "openwindow" || n === "closewindow" || n === "movewindow" || n === "movewindowv2"
                || n === "workspace" || n === "workspacev2" || n === "activespecial" || n === "activespecialv2"
                || n === "changefloatingmode" || n === "fullscreen" || n === "activewindowv2"
                || n === "focusedmon" || n === "monitoradded" || n === "monitorremoved")
                soon.restart()
        }
    }

    property string lastSig: ""

    function ingest(text) {
        var d
        try { d = JSON.parse(text) } catch (e) { return }
        clients = d.c || []
        monitors = d.m || []
        var active = clients.find(c => c.focusHistoryID === 0)
        activeAddress = active ? active.address : ""

        // Group app windows (not the scratchpads on special workspaces) by app key.
        var groups = {}
        var order = []
        var list = clients.filter(c => c.mapped && !c.hidden && c.class && c.workspace
                                       && !String(c.workspace.name || "").startsWith("special:"))
                          .sort((a, b) => a.focusHistoryID - b.focusHistoryID)
        for (var i = 0; i < list.length; i++) {
            var c = list[i]
            var k = keyFor(c.class)
            if (!groups[k]) { groups[k] = []; order.push(k) }
            groups[k].push({ address: c.address, title: c.title, floating: c.floating, cls: c.class,
                             workspace: c.workspace.name })
        }
        var sig = JSON.stringify(groups)
        if (sig !== lastSig) { lastSig = sig; windowsByKey = groups }
        var keys = Object.keys(groups).sort()
        if (keys.join("\n") !== runningOrder.join("\n")) runningOrder = keys
    }

    // ---- items -------------------------------------------------------------

    // Keys of running apps, sorted so the unpinned part of the dock stays still.
    property var runningOrder: []
    onRunningOrderChanged: rebuild()

    // Window class -> app key: a pinned entry claims its own windows first (its
    // StartupWMClass or id), then the desktop entry Quickshell guesses, then the class itself.
    property var keyCache: ({})
    function keyFor(cls) {
        if (keyCache[cls] !== undefined) return keyCache[cls]
        var lc = cls.toLowerCase()
        var key = ""
        for (var i = 0; i < pinned.length && !key; i++) {
            var e = DesktopEntries.byId(pinned[i])
            if (!e) continue
            var id = e.id.toLowerCase()
            if ((e.startupClass && e.startupClass.toLowerCase() === lc) || id === lc || id.endsWith("." + lc)) key = e.id
        }
        if (!key) {
            // The guess must look like the class, or a stray window gets some random app's icon.
            var h = DesktopEntries.heuristicLookup(cls)
            var flat = s => String(s || "").toLowerCase().replace(/[^a-z0-9]/g, "")
            var fc = flat(cls)
            var ok = h && fc.length > 0 && [h.id, h.startupClass, h.name].some(v => {
                var fv = flat(v)
                return fv.length > 0 && (fv.indexOf(fc) >= 0 || fc.indexOf(fv) >= 0)
            })
            key = ok ? h.id : "class:" + cls
        }
        if (entryCount > 0) keyCache[cls] = key
        return key
    }

    property var cache: ({})
    function itemFor(key, kind) {
        var ck = kind + ":" + key
        if (!cache[ck]) {
            var e = kind === "app" && !key.startsWith("class:") ? DesktopEntries.byId(key) : null
            var cls = key.startsWith("class:") ? key.slice(6) : key
            cache[ck] = {
                kind: kind,
                key: key,
                entry: e,
                name: e ? e.name : cls,
                icon: kind === "launcher" ? Quickshell.iconPath("slingscold", "view-app-grid")
                    : kind !== "app" ? ""
                    : Quickshell.iconPath(e && e.icon ? e.icon : cls.toLowerCase(), "application-x-executable")
            }
        }
        return cache[ck]
    }

    function rebuild() {
        var out = [itemFor("launcher", "launcher")]
        var seen = {}
        for (var i = 0; i < pinned.length; i++) {
            var p = pinned[i]
            if (entryCount > 0 && !DesktopEntries.byId(p)) continue   // uninstalled
            seen[p] = true
            out.push(itemFor(p, "app"))
        }
        var extra = runningOrder.filter(k => !seen[k])
        if (extra.length > 0) {
            out.push(itemFor("sep", "separator"))
            for (var j = 0; j < extra.length; j++) out.push(itemFor(extra[j], "app"))
        }
        out.push(itemFor("sep2", "separator"))
        out.push(itemFor("trash", "trash"))
        items = out
    }

    // ---- actions -----------------------------------------------------------

    function dispatch(lua) { Hyprland.dispatch(lua) }

    function focusWindow(w) {
        dispatch('hl.dsp.focus({ window = "address:' + w.address + '" })')
        if (w.floating) dispatch('hl.dsp.window.bring_to_top()')
    }

    function closeWindow(w) { dispatch('hl.dsp.window.close({ window = "address:' + w.address + '" })') }

    function launch(item) {
        if (item.entry) item.entry.execute()
        else Quickshell.execDetached(["sh", "-c", item.key.replace(/^class:/, "").toLowerCase()])
    }

    // Click on an app: open it, bring its last window forward, or cycle its windows.
    // Returns true when it starts the app.
    function activate(item) {
        var wins = windowsByKey[item.key] || []
        if (wins.length === 0) { launch(item); return true }
        var at = wins.findIndex(w => w.address === activeAddress)
        if (at < 0) focusWindow(wins[0])
        else if (wins.length > 1) {
            // Oldest-focused next, so repeated clicks walk through every window.
            focusWindow(wins[wins.length - 1])
        }
        return false
    }

    function quit(item) { (windowsByKey[item.key] || []).forEach(w => closeWindow(w)) }

    // ---- trash -------------------------------------------------------------

    property bool trashFull: false
    Process {
        id: trashProbe
        command: ["sh", "-c", "ls -A \"$HOME/.local/share/Trash/files\" 2>/dev/null | head -n 1"]
        stdout: StdioCollector { onStreamFinished: ds.trashFull = text.trim() !== "" }
    }
    Timer { interval: 3000; repeat: true; triggeredOnStart: true; running: ds.enabled; onTriggered: if (!trashProbe.running) trashProbe.running = true }
    function openTrash() { Quickshell.execDetached(["dolphin", "trash:/"]) }
    function emptyTrash() {
        Quickshell.execDetached(["gio", "trash", "--empty"])
        trashFull = false
    }
    function openLauncher() { Quickshell.execDetached(["qs", "ipc", "call", "launcher", "toggle"]) }

    IpcHandler {
        target: "dock"
        function toggle(): void { ds.toggle() }
        function show(): void { if (!ds.enabled) ds.toggle() }
        function hide(): void { if (ds.enabled) ds.toggle() }
    }
}
