pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// UI language of everything we draw (Settings, yt-dlp, power menu, panels, latto bar):
// English or French. Taken from LANG in ~/.config/locale.conf (written by
// Settings → Language), else from $LANG. English is the source text; French
// comes from i18n/fr/*.json ({"English text": "Texte français"}).
//
//   Lang.tr("Wi-Fi off")                 -> "Wi-Fi désactivé" in French
//   Lang.trf("%1 networks", n)           -> placeholders %1, %2…
//
// Switching is live: the file is watched, and every binding that calls tr()
// re-evaluates.
Singleton {
    id: lang

    readonly property string home: Quickshell.env("HOME")
    readonly property string envLang: Quickshell.env("LANG") || ""
    property string fileLang: ""
    readonly property string code: /^fr/i.test(fileLang !== "" ? fileLang : envLang) ? "fr" : "en"
    readonly property bool french: code === "fr"
    property var fr: ({})
    // True while Settings → Language switches (drives the "Changing language…" screen).
    property bool changing: false

    function tr(s) {
        if (code !== "fr") return s
        const t = fr[s]
        return t !== undefined && t !== "" ? t : s
    }
    function trf(s, ...args) {
        let out = tr(s)
        for (let i = 0; i < args.length; i++) out = out.split("%" + (i + 1)).join(String(args[i]))
        return out
    }

    FileView {
        path: lang.home + "/.config/locale.conf"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const m = text().match(/^\s*LANG\s*=\s*"?([^"\s]+)/m)
            lang.fileLang = m ? m[1] : ""
        }
        onLoadFailed: lang.fileLang = ""
    }

    Process {
        id: dict
        running: true
        command: ["sh", "-c", 'cat "$1"/*.json 2>/dev/null | jq -s "add // {}"', "sh", lang.home + "/.config/quickshell/i18n/fr"]
        stdout: StdioCollector {
            onStreamFinished: { try { lang.fr = JSON.parse(this.text) || {} } catch (e) { console.warn("i18n: bad French dictionary", e) } }
        }
    }

    // Dictionaries added or edited later are picked up when switching to French,
    // and every minute while in French.
    onCodeChanged: if (code === "fr") dict.running = true
    Timer { interval: 60000; repeat: true; running: lang.code === "fr"; onTriggered: dict.running = true }

    IpcHandler {
        target: "lang"
        function current(): string { return lang.code }
        function reload(): void { dict.running = true }
    }
}
