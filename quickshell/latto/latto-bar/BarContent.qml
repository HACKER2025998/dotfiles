import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import "../latto-island/services"
import "../latto-island/theme"
import "components"
import "../i18n"

Rectangle {
    id: root
    property var monitor
    property var panelWindow
    property real centerWidth: 340
    signal openTab(string tab)
    color: panelWindow ? panelWindow.barColor : Theme.bar
    radius: 0
    border.width: 0
    border.color: Theme.border
    // Both wings stay outside Latto's animated footprint. Optional labels
    // disappear first on smaller screens; controls remain available in Latto.
    readonly property real wingWidth: Math.max(0, (width - centerWidth - 24) / 2)
    readonly property bool roomy: wingWidth > 430

    property string popupKind: ""
    property var popupAnchor: null
    property bool tracksAgentPanel: false
    property string menuTitle: ""
    property var menuActions: []
    // Bar items, placed by ~/.config/latto/bar.json (Settings → Latto Bar):
    // {"left": [...], "right": [...], "clockFormat": "HH:mm"}. Missing file = this default.
    property var layoutLeft: ["workspaces", "caffeine", "record", "hotspot", "agents"]
    property var layoutRight: ["claude", "codex", "gemini", "tray", "notifications", "network",
        "bluetooth", "audio", "battery", "clock", "power"]
    property string clockFormat: "HH:mm"
    FileView {
        path: Quickshell.env("HOME") + "/.config/latto/bar.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const o = JSON.parse(text());
                if (Array.isArray(o.left)) root.layoutLeft = o.left;
                if (Array.isArray(o.right)) root.layoutRight = o.right;
                root.clockFormat = o.clockFormat || "HH:mm";
            } catch (e) {}
        }
    }
    readonly property var barItems: ({
        workspaces: workspacesItem, caffeine: caffeineItem, record: recordItem, hotspot: hotspotItem, agents: agentsItem,
        claude: claudeItem, codex: codexItem, gemini: geminiItem, tray: trayBarItem, notifications: notificationsItem,
        network: networkItem, bluetooth: bluetoothItem, audio: audioItem, battery: batteryItem, clock: clockItem,
        power: powerItem, settings: settingsItem
    })


    function dismissPopup() { popupKind = ""; }
    function syncAgentPanel() {
        const open = popupKind === "agents";
        if (open === tracksAgentPanel)
            return;
        tracksAgentPanel = open;
        Claude.trackAgentPanel(open);
    }
    function showControl(kind, button) {
        if (popupKind === kind && popupAnchor === button) {
            dismissPopup();
            return;
        }
        IslandState.closeRequested();
        popupAnchor = button;
        popupKind = kind;
    }
    function showWifi(button) { showControl("network", button); }
    function showAudio(button) { showControl("audio", button); }
    function showActions(button, title, actions) {
        dismissPopup();
        IslandState.closeRequested();
        popupAnchor = button;
        menuTitle = title;
        menuActions = actions;
        popupKind = "actions";
    }
    onPopupKindChanged: syncAgentPanel()
    Component.onDestruction: if (tracksAgentPanel) Claude.trackAgentPanel(false)
    function launch(command) { Quickshell.execDetached(command); }
    function script(relative) {
        launch(["bash", Quickshell.env("HOME") + "/.config/hypr/" + relative]);
    }
    Connections {
        target: root.panelWindow
        function onFullscreenChanged() { root.dismissPopup(); }
        function onOpenChanged() { if (root.panelWindow.open) root.dismissPopup(); }
    }
    Loader {
        active: root.popupKind !== "" && !!root.panelWindow
        sourceComponent: Component {
            BarPopover {
                hostWindow: root.panelWindow
                anchorItem: root.popupAnchor
                network: root.popupKind === "network"
                audio: root.popupKind === "audio"
                bluetooth: root.popupKind === "bluetooth"
                agents: root.popupKind === "agents"
                battery: root.popupKind === "battery"
                title: root.menuTitle
                actions: root.menuActions
                onDismissed: root.dismissPopup()
            }
        }
    }

    Item {
        anchors.left: parent.left
        anchors.leftMargin: 6
        height: parent.height
        width: root.wingWidth
        clip: true
        Row {
            id: leftRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Repeater {
                model: root.layoutLeft
                delegate: Loader {
                    required property string modelData
                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                    sourceComponent: root.barItems[modelData] || null
                    visible: item !== null && (item.barWanted === undefined || item.barWanted)
                }
            }
        }

    }

    Item {
        anchors.right: parent.right
        anchors.rightMargin: 6
        height: parent.height
        width: root.wingWidth
        clip: true
        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Repeater {
                model: root.layoutRight
                delegate: Loader {
                    required property string modelData
                    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                    sourceComponent: root.barItems[modelData] || null
                    visible: item !== null && (item.barWanted === undefined || item.barWanted)
                }
            }
        }
    }

    Component {
        id: workspacesItem
        // Workspaces: the current one in full contrast with an accent underline.
        Row {
            id: workspaces
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0
            Repeater {
                model: Hyprland.workspaces
                delegate: Item {
                    id: ws
                    required property var modelData
                    readonly property bool selected: root.monitor && root.monitor.activeWorkspace === modelData
                    visible: modelData.id > 0 && (!root.monitor || modelData.monitor === root.monitor)
                    width: visible ? 26 : 0
                    height: 28
                    Accessible.role: Accessible.Button
                    Accessible.name: "Workspace " + modelData.name
                    Text {
                        anchors.centerIn: parent
                        text: ws.modelData.name
                        color: ws.selected ? Theme.text : wsMouse.containsMouse ? Theme.textSecondary : Theme.textTertiary
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: ws.selected ? Font.DemiBold : Font.Medium
                        Behavior on color { ColorAnimation { duration: 120 } }
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        width: ws.selected ? 12 : 0
                        height: 2
                        radius: 1
                        color: Theme.accent
                        Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    }
                    MouseArea {
                        id: wsMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Hyprland.dispatch("workspace " + ws.modelData.name)
                        onWheel: wheel => Hyprland.dispatch("workspace " + (wheel.angleDelta.y > 0 ? "m-1" : "m+1"))
                    }
                }
            }
        }
    }

    Component {
        id: caffeineItem
        BarButton {
            id: caffeineButton
            icon: "coffee"
            active: Caffeine.active
            tint: Caffeine.active ? Theme.accent : Theme.textTertiary
            tooltip: Caffeine.active ? Lang.tr("Keep awake is on · click to allow sleep") : Lang.tr("Keep awake is off · click to keep the screen awake")
            onClicked: Caffeine.toggle()
            onSecondaryClicked: root.showActions(caffeineButton, Lang.tr("Keep awake"), [
                {label: Caffeine.active ? Lang.tr("Allow sleep") : Lang.tr("Keep awake"), icon: "coffee", run: () => Caffeine.toggle()},
                {label: Lang.tr("Lock screen"), icon: "lock", run: () => root.launch(["hyprlock"])}
            ])
        }
    }

    Component {
        id: recordItem
        // Screen recording (same script as SUPER + ALT + S): click, pick the sound, then a screen
        // or an area, click again to stop. Red with the elapsed time while recording.
        BarButton {
            id: recordButton
            property bool recording: false
            property int elapsed: 0
            icon: recording ? "stop" : "record"
            text: recording ? Math.floor(elapsed / 60) + ":" + String(elapsed % 60).padStart(2, "0") : ""
            tint: recording ? Theme.red : Theme.textTertiary
            active: recording
            tooltip: recording ? Lang.tr("Recording the screen · click to stop") : Lang.tr("Record the screen · pick the sound, then click a screen or drag an area (Super+Alt+S)")
            onClicked: {
                root.script("scripts/ScreenRecord.sh");
                recordPoll.restart();
            }
            onSecondaryClicked: root.showActions(recordButton, Lang.tr("Screen recording"), [
                {label: recording ? Lang.tr("Stop recording") : Lang.tr("Record the screen"), icon: recording ? "stop" : "record", run: () => root.script("scripts/ScreenRecord.sh")},
                {label: Lang.tr("Open recordings folder"), icon: "folder", run: () => root.launch(["bash", "-c", "d=\"$(xdg-user-dir VIDEOS 2>/dev/null || echo $HOME/Videos)/Recordings\"; mkdir -p \"$d\"; xdg-open \"$d\""])}
            ])
            onRecordingChanged: elapsed = 0
            Process {
                id: recordCheck
                command: ["sh", "-c", "f=\"${XDG_RUNTIME_DIR:-/tmp}/screenrecord.pid\"; [ -s \"$f\" ] && kill -0 \"$(cat \"$f\")\" 2>/dev/null"]
                onExited: code => recordButton.recording = code === 0
            }
            Timer {
                id: recordPoll
                interval: 1000
                repeat: true
                running: true
                triggeredOnStart: true
                onTriggered: {
                    if (recordButton.recording)
                        recordButton.elapsed += 1;
                    if (!recordCheck.running)
                        recordCheck.running = true;
                }
            }
        }
    }

    Component {
        id: hotspotItem
        // Personal hotspot (Settings → Wi-Fi): iPhone-style green pill with a chain link while at
        // least one device is connected to it, gone otherwise. Click = Settings → Wi-Fi.
        BarButton {
            id: hotspotButton
            property int clients: 0
            property bool barWanted: clients > 0
            icon: "link"
            text: clients > 1 ? String(clients) : ""
            tint: "white"
            implicitHeight: 22
            implicitWidth: text !== "" ? 48 : 34
            radius: 11
            color: "#30d158"   // iPhone hotspot green, whatever the theme
            tooltip: clients === 1 ? Lang.tr("Personal hotspot · 1 device connected")
                : Lang.trf("Personal hotspot · %1 devices connected", clients)
            onClicked: root.launch([Quickshell.env("HOME") + "/.config/quickshell/scripts/hyprsettings.sh", "wifi"])
            // Stations on every interface in AP mode (ap0 next to the Wi-Fi, or the card itself).
            Process {
                id: hotspotCheck
                command: ["sh", "-c", "for d in $(iw dev 2>/dev/null | awk '$1==\"Interface\"{i=$2} $1==\"type\" && $2==\"AP\"{print i}'); do iw dev \"$d\" station dump; done 2>/dev/null | grep -c '^Station'"]
                stdout: StdioCollector { onStreamFinished: hotspotButton.clients = parseInt(this.text.trim().split("\n").pop()) || 0 }
            }
            Timer {
                interval: 3000
                repeat: true
                running: true
                triggeredOnStart: true
                onTriggered: if (!hotspotCheck.running) hotspotCheck.running = true
            }
        }
    }

    Component {
        id: agentsItem
        BarButton {
            id: agentsButton
            readonly property int waiting: Claude.sessions.filter(session => session.state === "input").length
            icon: "agents"
            property bool barWanted: Claude.count > 0 || root.popupKind === "agents"
            text: Claude.count > 0 ? String(Claude.count) : ""
            tint: waiting > 0 ? Theme.orange : Claude.count > 0 ? Theme.accent : Theme.textTertiary
            active: root.popupKind === "agents"
            tooltip: Lang.trf("Agent activity · %1 active", Claude.count) + (waiting > 0 ? Lang.trf(" · %1 need input", waiting) : "")
            onClicked: root.showControl("agents", agentsButton)
        }
    }

    Component {
        id: claudeItem
        // Claude Code, Codex and Gemini CLI, as on the old Waybar: dimmed when no
        // session is running; click opens a new session in kitty.
        AppleIcon {
            kind: "claude"
            interval: 15000
            iconHeight: 17
            command: ["kitty", "--directory", Quickshell.env("HOME"), "claude"]
        }
    }

    Component {
        id: codexItem
        AppleIcon {
            kind: "codex"
            interval: 15000
            iconHeight: 17
            command: ["kitty", "--directory", Quickshell.env("HOME"), "codex"]
        }
    }

    Component {
        id: geminiItem
        AppleIcon {
            kind: "gemini"
            interval: 15000
            iconHeight: 17
            command: ["kitty", "--directory", Quickshell.env("HOME"), "gemini"]
        }
    }

    Component {
        id: trayBarItem
        Row {
            property bool barWanted: root.roomy
            spacing: 2
            Repeater {
                model: SystemTray.items
                delegate: Item {
                    id: trayItem
                    required property var modelData
                    // Network is handled by the bar's dedicated Wi-Fi
                    // control; don't duplicate NetworkManager's applet.
                    visible: !/nm-applet|nm-tray|networkmanager|network manager/i.test(
                        (modelData.id || "") + " " + (modelData.title || ""))
                    width: visible ? 28 : 0
                    height: 28
                    Image {
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        source: trayItem.modelData.icon
                    }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: mouse => {
                            const pos = trayItem.mapToItem(root, 0, trayItem.height);
                            if (mouse.button === Qt.RightButton || trayItem.modelData.onlyMenu)
                                trayItem.modelData.display(root.panelWindow, pos.x, pos.y);
                            else if (mouse.button === Qt.MiddleButton)
                                trayItem.modelData.secondaryActivate();
                            else trayItem.modelData.activate();
                        }
                        onWheel: wheel => trayItem.modelData.scroll(wheel.angleDelta.y, false)
                    }
                }
            }
        }
    }

    Component {
        id: notificationsItem
        BarButton {
            id: notificationsButton
            icon: Notifications.doNotDisturb ? "moon" : "bell"
            text: Notifications.count > 99 ? "99+" : Notifications.count > 0 ? String(Notifications.count) : ""
            tint: Theme.textSecondary
            tooltip: (Notifications.doNotDisturb ? Lang.tr("Do not disturb is on · click to turn off") : Lang.tr("Click to turn on Do not disturb")) + Lang.trf(" · %1 notifications · right click for more", Notifications.count)
            // Click switches Do Not Disturb; the notification list is in the right-click menu.
            onClicked: Notifications.toggleDoNotDisturb()
            onSecondaryClicked: root.showActions(notificationsButton, Lang.tr("Notifications"), [
                {label: Lang.tr("Show notifications"), icon: "bell", run: () => root.openTab("notifications")},
                {label: Notifications.doNotDisturb ? Lang.tr("Disable Do Not Disturb") : Lang.tr("Do Not Disturb"), icon: "moon", run: () => Notifications.toggleDoNotDisturb()},
                {label: Lang.tr("Clear notifications"), icon: "close", run: () => Notifications.clearAll()}
            ])
        }
    }

    Component {
        id: networkItem
        BarButton {
            id: networkButton
            property bool barWanted: root.wingWidth > 260
            icon: !Network.online ? "wifiOff"
                : !Network.onWifi ? "wifi3"
                : Network.wifiSignal >= 67 ? "wifi3" : Network.wifiSignal >= 34 ? "wifi2" : "wifi1"
            tint: Network.online ? Theme.textSecondary : Theme.red
            tooltip: Network.connections.filter(c => c.type === "802-11-wireless" || c.type === "802-3-ethernet")
                .map(c => c.name).join(", ") || Lang.tr("Disconnected")
            active: root.popupKind === "network"
            onClicked: root.showWifi(networkButton)
            onSecondaryClicked: root.showActions(networkButton, Lang.tr("Network"), [
                {label: Lang.tr("Wi-Fi networks"), icon: "wifi", run: () => root.showWifi(networkButton)},
                {label: Network.wifiEnabled ? Lang.tr("Turn Wi-Fi off") : Lang.tr("Turn Wi-Fi on"), icon: "wifiOff", run: () => Network.toggleWifi()},
                {label: Lang.tr("Connection settings"), icon: "settings", run: () => root.launch(["kitty", "nmtui"])}
            ])
        }
    }

    Component {
        id: bluetoothItem
        BarButton {
            id: bluetoothButton
            property bool barWanted: root.roomy && Bluetooth.available
            icon: "bluetooth"
            tint: Bluetooth.connected.length > 0 ? Theme.textSecondary : Theme.textTertiary
            tooltip: Lang.tr("Bluetooth · right click for actions")
            active: root.popupKind === "bluetooth"
            onClicked: root.showControl("bluetooth", bluetoothButton)
            onSecondaryClicked: root.showActions(bluetoothButton, "Bluetooth", [
                {label: Bluetooth.enabled ? Lang.tr("Turn Bluetooth off") : Lang.tr("Turn Bluetooth on"), icon: "bluetooth", run: () => Bluetooth.toggle()},
                {label: Lang.tr("Manage devices"), icon: "settings", run: () => root.launch(["blueman-manager"])}
            ])
        }
    }

    Component {
        id: audioItem
        BarButton {
            id: audioButton
            icon: Audio.muted ? "volumeOff" : "volume"
            tint: Audio.muted ? Theme.textTertiary : Theme.textSecondary
            tooltip: (Audio.muted ? Lang.tr("Muted") : Lang.trf("Volume %1%", Math.round(Audio.volume * 100))) + Lang.tr(" · scroll to adjust · right click for actions")
            active: root.popupKind === "audio"
            onClicked: root.showAudio(audioButton)
            onSecondaryClicked: root.showActions(audioButton, Lang.tr("Audio"), [
                {label: Audio.muted ? Lang.tr("Unmute output") : Lang.tr("Mute output"), icon: "volumeOff", run: () => Audio.toggleMute()},
                {label: Audio.microphoneMuted ? Lang.tr("Unmute microphone") : Lang.tr("Mute microphone"), icon: "mic", run: () => Audio.toggleMicrophone()},
                {label: Lang.tr("Output settings"), icon: "settings", run: () => root.launch(["pavucontrol", "-t", "3"])},
                {label: Lang.tr("Input settings"), icon: "mic", run: () => root.launch(["pavucontrol", "-t", "4"])}
            ])
            onScrolled: delta => Audio.setVolume(Audio.volume + (delta > 0 ? 0.05 : -0.05))
        }
    }

    Component {
        id: batteryItem
        // iOS 27 battery (Percentage On): number cut out of a solid pill.
        IosBattery {
            id: batteryButton
            bodyHeight: 13
            active: root.popupKind === "battery"
            onClicked: root.showControl("battery", batteryButton)
        }
    }

    Component {
        id: clockItem
        // Clock: always in the same place, whatever the island is showing.
        Text {
            id: barClock
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: 10
            rightPadding: 6
            text: Qt.formatDateTime(barTime.date, root.clockFormat)
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: 12
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
            SystemClock { id: barTime; precision: /s/.test(root.clockFormat) ? SystemClock.Seconds : SystemClock.Minutes }

        }
    }

    Component {
        id: powerItem
        // Power menu (quickshell/PowerPanel.qml), always last on the right.
        BarButton {
            icon: "power"
            tint: Theme.textSecondary
            tooltip: Lang.tr("Sleep, hibernate, restart, shut down")
            onClicked: root.launch(["qs", "-p", Quickshell.env("HOME") + "/.config/quickshell", "ipc", "call", "power", "toggle"])
        }
    }

    Component {
        id: settingsItem
        // Settings (HyprSettingsLatto).
        BarButton {
            icon: "settings"
            tint: Theme.textSecondary
            tooltip: Lang.tr("Settings")
            onClicked: root.launch([Quickshell.env("HOME") + "/.config/quickshell/scripts/hyprsettings.sh"])
        }
    }
}
