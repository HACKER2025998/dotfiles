pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../i18n"

// Runs commands and hands back their output: Sh.run(["cmd", "arg"], (out, code, err) => ...).
Singleton {
    id: sh

    readonly property string home: Quickshell.env("HOME")
    readonly property string appDir: home + "/.config/quickshell/hyprsettings"
    readonly property string dataDir: home + "/.config/hyprsettings-latto"

    Component {
        id: procComp
        Process {
            id: p
            property var cb: null
            property int code: -1
            property bool outDone: false
            property bool errDone: false
            property bool fired: false
            function finish() {
                if (fired || code < 0 || !outDone || !errDone) return
                fired = true
                if (cb) {
                    try { cb(p.stdout.text, code, p.stderr.text) } catch (e) { console.warn("Sh callback:", e, e.stack, JSON.stringify(p.command).slice(0, 120)) }
                }
                Qt.callLater(() => p.destroy())
            }
            stdout: StdioCollector { onStreamFinished: { p.outDone = true; p.finish() } }
            stderr: StdioCollector { onStreamFinished: { p.errDone = true; p.finish() } }
            onExited: (exitCode, status) => { p.code = exitCode; p.finish() }
        }
    }

    function run(cmd, cb, env) {
        const p = procComp.createObject(sh, { command: cmd, cb: cb || null })
        if (env) p.environment = env
        p.running = true
        return p
    }

    // Shell script with positional arguments: Sh.script('echo "$1"', ["x"], cb)
    function script(text, args, cb) {
        return run(["sh", "-c", text, "sh"].concat(args || []), cb)
    }

    function detached(cmd) { Quickshell.execDetached(cmd) }

    function notify(title, body) {
        Quickshell.execDetached(["notify-send", "-a", Lang.tr("Settings"), "-i", "preferences-system", title, body || ""])
    }
}
