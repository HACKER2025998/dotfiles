//@ pragma AppId hyprsettings-latto

import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import "island/theme"
import "services"
import "components"
import "i18n"

// HyprSettingsLatto ("Settings"): one window for the whole desktop — Wi-Fi, Bluetooth,
// sound, screen, battery, sleep and hibernation, look, latto bar, keyboard, touchpad,
// keybinds, default apps. Own Quickshell instance, opened by ../scripts/hyprsettings.sh
// (SUPER+CTRL+S, launcher entry "Settings", gear in the latto bar).
ShellRoot {
    id: app

    readonly property var pages: [
        { id: "wifi", label: "Wi-Fi", icon: "\u{F05A9}", color: "#0a84ff", keys: "wifi wireless network internet password wifi sans fil réseau internet mot de passe" },
        { id: "bluetooth", label: "Bluetooth", icon: "\u{F00AF}", color: "#0a84ff", keys: "bluetooth headphones earbuds devices bluetooth casque écouteurs appareils" },
        { id: "network", label: "Network", icon: "\u{F0317}", color: "#0a84ff", keys: "network ethernet vpn ip dns airplane mode réseau ethernet vpn ip dns mode avion" },
        { sep: true },
        { id: "sound", label: "Sound", icon: "\u{F057E}", color: "#ff375f", keys: "sound volume audio microphone speaker output input son volume audio micro haut-parleur sortie entrée" },
        { id: "display", label: "Display", icon: "\u{F0379}", color: "#5e5ce6", keys: "display screen brightness night light monitor resolution scale écran luminosité veilleuse moniteur résolution échelle" },
        { id: "battery", label: "Battery", icon: "\u{F0079}", color: "#30d158", keys: "battery energy profile performance power saver charge health batterie énergie profil performance économie charge santé" },
        { id: "energy", label: "Energy", icon: "\u{F140B}", color: "#30d158", keys: "energy power saver low power mode balanced performance efficiency cores turbo watts énergie économie mode basse consommation équilibré performance cœurs turbo watts" },
        { id: "sleep", label: "Sleep & Hibernation", icon: "\u{F0904}", color: "#5e5ce6", keys: "sleep hibernate lock idle lid power button veille hibernation verrouillage inactivité capot bouton" },
        { sep: true },
        { id: "appearance", label: "Appearance", icon: "\u{F03D8}", color: "#ff9f0a", keys: "appearance theme wallpaper colors icons cursor font dark apparence thème fond d'écran couleurs icônes curseur police sombre" },
        { id: "windows", label: "Windows & Animations", icon: "\u{F05AF}", color: "#64d2ff", keys: "windows gaps borders rounding blur opacity animations hyprland fenêtres espaces bordures arrondi flou opacité animations hyprland" },
        { id: "bar", label: "Latto Bar", icon: "\u{F056E}", color: "#ff9f0a", keys: "bar latto layout icons clock order barre latto disposition icônes horloge ordre" },
        { id: "island", label: "Island & Notifications", icon: "\u{F009A}", color: "#ff453a", keys: "island notifications do not disturb lyrics clipboard latto île notifications ne pas déranger paroles presse-papiers latto" },
        { sep: true },
        { id: "keyboard", label: "Keyboard", icon: "\u{F030C}", color: "#8e8e93", keys: "keyboard layout azerty qwerty repeat clavier disposition azerty qwerty répétition" },
        { id: "mouse", label: "Mouse & Touchpad", icon: "\u{F037D}", color: "#8e8e93", keys: "mouse touchpad trackpad scroll speed gestures souris pavé tactile défilement vitesse gestes" },
        { id: "keybinds", label: "Keybinds", icon: "\u{F0633}", color: "#8e8e93", keys: "keybinds shortcuts keys super raccourcis touches keybinds super" },
        { sep: true },
        { id: "language", label: "Language & Region", icon: "\u{F05CA}", color: "#0a84ff", keys: "language region english french locale keyboard langue région anglais français clavier" },
        { id: "datetime", label: "Date & Time", icon: "\u{F0150}", color: "#ff453a", keys: "date time timezone clock ntp date heure fuseau horaire horloge ntp" },
        { id: "apps", label: "Default Apps", icon: "\u{F003B}", color: "#bf5af2", keys: "default apps browser files terminal startup applications défaut navigateur fichiers terminal démarrage" },
        { id: "about", label: "System", icon: "\u{F02FC}", color: "#8e8e93", keys: "system about information updates disk memory système à propos informations mises à jour disque mémoire" }
    ]

    property string current: "wifi"
    // Page actually loaded: changes one event after `current`, once the keyboard focus is
    // back on the window (a focused field destroyed with its page crashes Quickshell 0.3.2).
    property string shown: "wifi"
    onCurrentChanged: {
        if (!search.input.activeFocus) focusSink.forceActiveFocus()
        Qt.callLater(() => app.shown = app.current)
    }
    property string query: ""

    function pageFile(id) { return "pages/" + id.charAt(0).toUpperCase() + id.slice(1) + ".qml" }
    function open(id) {
        if (pages.some(p => p.id === id)) current = id
    }
    function matches(p) {
        if (p.sep) return query === ""
        const q = query.trim().toLowerCase()
        return q === "" || (p.label + " " + Lang.tr(p.label) + " " + p.keys).toLowerCase().includes(q)
    }

    // The search field must drop the focus first: Quickshell 0.3.2 / Qt 6.12.1 segfaults
    // while destroying a focused TextInput.
    function quit() {
        search.input.focus = false
        focusSink.focus = false
        Qt.callLater(Qt.quit)
    }

    IpcHandler {
        target: "settings"
        function show(): void { }
        function open(page: string): void { app.open(page) }
        function quit(): void { app.quit() }
        // For scripts and tests: hyprSet general.gaps_in 8 (value as JSON).
        function hyprSet(key: string, json: string): void { Hypr.set(key, JSON.parse(json)) }
        function hyprReset(key: string): void { Hypr.reset(key) }
        function idlePreview(): string { return Power.idleText() }
        function systemPreview(): string { return Power.sleepText() + "\n" + Power.logindText() + "\n" + Power.upowerText() }
    }

    FloatingWindow {
        id: win
        title: Lang.tr("Settings")
        implicitWidth: 1060
        implicitHeight: 720
        color: Theme.popover
        onVisibleChanged: if (!visible) app.quit()

        Item {
            id: focusSink
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: {
                if (app.query !== "") { search.text = ""; return }
                app.quit()
            }
            Keys.onPressed: event => {
                if (event.key === Qt.Key_F && (event.modifiers & Qt.ControlModifier)) {
                    search.input.forceActiveFocus(); event.accepted = true
                } else if (event.key === Qt.Key_W && (event.modifiers & Qt.ControlModifier)) {
                    app.quit(); event.accepted = true
                }
            }

            // ---------------- sidebar
            Rectangle {
                id: sidebar
                width: 250
                height: parent.height
                color: Theme.bar

                Column {
                    id: head
                    x: 14
                    y: 16
                    width: parent.width - 28
                    spacing: 12
                    Row {
                        spacing: 10
                        Rectangle {
                            width: 34; height: 34; radius: 9
                            gradient: Gradient {
                                GradientStop { position: 0; color: "#8e8e93" }
                                GradientStop { position: 1; color: "#48484a" }
                            }
                            Text {
                                anchors.centerIn: parent
                                text: "\u{F0493}"
                                color: "white"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 20
                            }
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            Text { text: Lang.tr("Settings"); color: Theme.text; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Bold }
                            Text { text: "HyprSettingsLatto"; color: Theme.textTertiary; font.family: Theme.fontFamily; font.pixelSize: 10 }
                        }
                    }
                    Field {
                        id: search
                        width: parent.width
                        icon: "\u{F0349}"
                        placeholder: Lang.tr("Search  (Ctrl+F)")
                        onTextChanged: app.query = text
                        onAccepted: {
                            const first = app.pages.find(p => !p.sep && app.matches(p))
                            if (first) app.current = first.id
                        }
                    }
                }

                ListView {
                    id: nav
                    anchors.top: head.bottom
                    anchors.topMargin: 12
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 10
                    width: parent.width
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: app.pages.filter(p => app.matches(p))
                    delegate: Item {
                        id: navItem
                        required property var modelData
                        width: nav.width
                        height: modelData.sep ? 14 : 34
                        Rectangle {
                            visible: !!navItem.modelData.sep
                            anchors.centerIn: parent
                            width: parent.width - 32
                            height: 1
                            color: Theme.border
                        }
                        Rectangle {
                            visible: !navItem.modelData.sep
                            x: 10
                            width: parent.width - 20
                            height: parent.height
                            radius: 8
                            readonly property bool sel: app.current === navItem.modelData.id
                            color: sel ? Theme.accent : navArea.containsMouse ? Theme.surface : "transparent"
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                x: 7
                                spacing: 10
                                Rectangle {
                                    width: 22; height: 22; radius: 6
                                    color: navItem.modelData.color || "gray"
                                    Text {
                                        anchors.centerIn: parent
                                        text: navItem.modelData.icon || ""
                                        color: "white"
                                        font.family: "JetBrainsMono Nerd Font"
                                        font.pixelSize: 13
                                    }
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Lang.tr(navItem.modelData.label || "")
                                    color: parent.parent.sel ? "white" : Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                }
                            }
                            MouseArea {
                                id: navArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: app.current = navItem.modelData.id
                            }
                        }
                    }
                }
            }
            Rectangle {
                anchors.left: sidebar.right
                width: 1
                height: parent.height
                color: Theme.border
            }

            // ---------------- page
            Loader {
                id: pageLoader
                anchors.left: sidebar.right
                anchors.leftMargin: 1
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                source: app.pageFile(app.shown)
                asynchronous: false
                opacity: status === Loader.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
                onStatusChanged: if (status === Loader.Error) console.warn("page failed:", source)
            }
            // iPhone-style screen while the language changes.
            Rectangle {
                id: langOverlay
                anchors.fill: parent
                z: 100
                color: Theme.popover
                opacity: Lang.changing ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                MouseArea { anchors.fill: parent; hoverEnabled: true }
                Column {
                    anchors.centerIn: parent
                    spacing: 18
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "\u{F0453}"
                        color: Theme.textSecondary
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 34
                        RotationAnimation on rotation { running: langOverlay.visible; loops: Animation.Infinite; from: 0; to: 360; duration: 1000 }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Lang.tr("Changing language…")
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                    }
                }
            }
            Text {
                visible: pageLoader.status === Loader.Error
                anchors.centerIn: pageLoader
                text: Lang.tr("This page could not be opened.")
                color: Theme.textSecondary
                font.family: Theme.fontFamily
            }
        }
    }

    Component.onCompleted: {
        const want = Quickshell.env("HYPRSETTINGS_PAGE")
        if (want) open(want)
    }
}
