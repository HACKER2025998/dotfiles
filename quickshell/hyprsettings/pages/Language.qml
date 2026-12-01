import QtQuick
import "../components"
import "../services"
import "../i18n"
import "../island/theme"

Page {
    id: page
    title: Lang.tr("Language & Region")
    subtitle: Lang.tr("The language of Settings, the bar, the panels and your apps. Keyboard layouts are on the Keyboard page.")

    property string systemLang: ""
    property string msg: ""
    property string msgKind: "info"
    property bool alsoSystem: false

    function load() {
        Sh.run(["sh", "-c", ". /etc/locale.conf 2>/dev/null; echo \"$LANG\""], out => page.systemLang = out.trim())
    }
    function choose(code) {
        if (code === Lang.code && !page.alsoSystem) return
        Lang.changing = true
        page.msg = ""
        const started = Date.now()
        Sh.run([Sh.appDir + "/bin/set-language.sh", code].concat(page.alsoSystem ? ["system"] : []), (out, rc, err) => {
            // Keep the screen up a moment, like on a phone, so the switch is visible.
            const wait = Math.max(0, 1400 - (Date.now() - started))
            done.rc = rc
            done.interval = wait + 1
            done.restart()
        })
    }
    Timer {
        id: done
        property int rc: 0
        onTriggered: {
            Lang.changing = false
            page.load()
            if (rc === 3) { page.msg = Lang.tr("This language is not installed on the system and could not be added."); page.msgKind = "error" }
            else if (rc === 4) { page.msg = Lang.tr("Your language changed, but not the login screen's (password refused)."); page.msgKind = "warn" }
            else if (rc !== 0) { page.msg = Lang.tr("The language could not be changed."); page.msgKind = "error" }
            else { page.msg = Lang.tr("Done. Apps that are already open switch the next time you open them, or after you log out."); page.msgKind = "ok" }
        }
    }
    Component.onCompleted: load()

    Group {
        title: Lang.tr("Display language")
        Repeater {
            model: [{ code: "en", name: "English", native: "English", flag: "EN" }, { code: "fr", name: "French", native: "Français", flag: "FR" }]
            delegate: SRow {
                required property var modelData
                label: modelData.native
                hint: Lang.tr(modelData.name)
                icon: "\u{F05CA}"
                iconColor: Lang.code === modelData.code ? "#0a84ff" : "#636366"
                clickable: true
                onClicked: page.choose(modelData.code)
                Text {
                    visible: Lang.code === modelData.code
                    text: "\u{F012C}"
                    color: Theme.accent
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 18
                }
            }
        }
        SRow {
            label: Lang.tr("Also for the login screen and other users")
            hint: Lang.tr("Changes the system language too (password asked).") + (page.systemLang !== "" ? "  " + Lang.trf("Now: %1", page.systemLang) : "")
            Toggle { checked: page.alsoSystem; onToggled: v => page.alsoSystem = v }
        }
    }
    Note { text: page.msg; kind: page.msgKind }

    Group {
        title: Lang.tr("Keyboard")
        SRow {
            label: Lang.tr("Keyboard layouts")
            hint: Lang.tr("Every layout and variant is available: AZERTY, QWERTY, QWERTZ, Arabic, Russian…")
            icon: "\u{F030C}"
            iconColor: "#8e8e93"
            clickable: true
            onClicked: Sh.detached(["qs", "-p", Sh.appDir, "ipc", "call", "settings", "open", "keyboard"])
            Value { text: "›" }
        }
    }

    Group {
        footer: Lang.tr("Dates and times follow the language. The time zone is on the Date & Time page.")
    }
}
