import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import "../latto-island/services"
import "../latto-island/theme"
import "components"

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
            Item { width: 8; height: 1 }
            BarButton {
                id: caffeineButton
                icon: "coffee"
                active: Caffeine.active
                tint: Caffeine.active ? Theme.accent : Theme.textTertiary
                tooltip: Caffeine.active ? "Keep awake is on · click to allow sleep" : "Keep awake is off · click to keep the screen awake"
                onClicked: Caffeine.toggle()
                onSecondaryClicked: root.showActions(caffeineButton, "Keep awake", [
                    {label: Caffeine.active ? "Allow sleep" : "Keep awake", icon: "coffee", run: () => Caffeine.toggle()},
                    {label: "Lock screen", icon: "lock", run: () => root.launch(["hyprlock"])}
                ])
            }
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
                tooltip: recording ? "Recording the screen · click to stop" : "Record the screen · pick the sound, then click a screen or drag an area (Super+Alt+S)"
                onClicked: {
                    root.script("scripts/ScreenRecord.sh");
                    recordPoll.restart();
                }
                onSecondaryClicked: root.showActions(recordButton, "Screen recording", [
                    {label: recording ? "Stop recording" : "Record the screen", icon: recording ? "stop" : "record", run: () => root.script("scripts/ScreenRecord.sh")},
                    {label: "Open recordings folder", icon: "folder", run: () => root.launch(["bash", "-c", "d=\"$(xdg-user-dir VIDEOS 2>/dev/null || echo $HOME/Videos)/Recordings\"; mkdir -p \"$d\"; xdg-open \"$d\""])}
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
            BarButton {
                id: agentsButton
                readonly property int waiting: Claude.sessions.filter(session => session.state === "input").length
                icon: "agents"
                visible: Claude.count > 0 || root.popupKind === "agents"
                text: Claude.count > 0 ? String(Claude.count) : ""
                tint: waiting > 0 ? Theme.orange : Claude.count > 0 ? Theme.accent : Theme.textTertiary
                active: root.popupKind === "agents"
                tooltip: "Agent activity · " + Claude.count + " active" + (waiting > 0 ? " · " + waiting + " need input" : "")
                onClicked: root.showControl("agents", agentsButton)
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
            // Claude Code, Codex and Gemini CLI, as on the old Waybar: dimmed when no
            // session is running; click opens a new session in kitty.
            AppleIcon {
                kind: "claude"
                interval: 15000
                iconHeight: 17
                command: ["kitty", "--directory", Quickshell.env("HOME"), "claude"]
            }
            AppleIcon {
                kind: "codex"
                interval: 15000
                iconHeight: 17
                command: ["kitty", "--directory", Quickshell.env("HOME"), "codex"]
            }
            AppleIcon {
                kind: "gemini"
                interval: 15000
                iconHeight: 17
                command: ["kitty", "--directory", Quickshell.env("HOME"), "gemini"]
            }
            Item { width: 6; height: 1 }
            Row {
                visible: root.roomy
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
            BarButton {
                id: notificationsButton
                icon: Notifications.doNotDisturb ? "moon" : "bell"
                text: Notifications.count > 99 ? "99+" : Notifications.count > 0 ? String(Notifications.count) : ""
                tint: Theme.textSecondary
                tooltip: (Notifications.doNotDisturb ? "Do not disturb is on · click to turn off" : "Click to turn on Do not disturb") + " · " + Notifications.count + " notifications · right click for more"
                // Click switches Do Not Disturb; the notification list is in the right-click menu.
                onClicked: Notifications.toggleDoNotDisturb()
                onSecondaryClicked: root.showActions(notificationsButton, "Notifications", [
                    {label: "Show notifications", icon: "bell", run: () => root.openTab("notifications")},
                    {label: Notifications.doNotDisturb ? "Disable Do Not Disturb" : "Do Not Disturb", icon: "moon", run: () => Notifications.toggleDoNotDisturb()},
                    {label: "Clear notifications", icon: "close", run: () => Notifications.clearAll()}
                ])
            }
            BarButton {
                id: networkButton
                visible: root.wingWidth > 260
                icon: !Network.online ? "wifiOff"
                    : !Network.onWifi ? "wifi3"
                    : Network.wifiSignal >= 67 ? "wifi3" : Network.wifiSignal >= 34 ? "wifi2" : "wifi1"
                tint: Network.online ? Theme.textSecondary : Theme.red
                tooltip: Network.connections.filter(c => c.type === "802-11-wireless" || c.type === "802-3-ethernet")
                    .map(c => c.name).join(", ") || "Disconnected"
                active: root.popupKind === "network"
                onClicked: root.showWifi(networkButton)
                onSecondaryClicked: root.showActions(networkButton, "Network", [
                    {label: "Wi-Fi networks", icon: "wifi", run: () => root.showWifi(networkButton)},
                    {label: Network.wifiEnabled ? "Turn Wi-Fi off" : "Turn Wi-Fi on", icon: "wifiOff", run: () => Network.toggleWifi()},
                    {label: "Connection settings", icon: "settings", run: () => root.launch(["kitty", "nmtui"])}
                ])
            }
            BarButton {
                id: bluetoothButton
                visible: root.roomy && Bluetooth.available
                icon: "bluetooth"
                tint: Bluetooth.connected.length > 0 ? Theme.textSecondary : Theme.textTertiary
                tooltip: "Bluetooth · right click for actions"
                active: root.popupKind === "bluetooth"
                onClicked: root.showControl("bluetooth", bluetoothButton)
                onSecondaryClicked: root.showActions(bluetoothButton, "Bluetooth", [
                    {label: Bluetooth.enabled ? "Turn Bluetooth off" : "Turn Bluetooth on", icon: "bluetooth", run: () => Bluetooth.toggle()},
                    {label: "Manage devices", icon: "settings", run: () => root.launch(["blueman-manager"])}
                ])
            }
            BarButton {
                id: audioButton
                icon: Audio.muted ? "volumeOff" : "volume"
                tint: Audio.muted ? Theme.textTertiary : Theme.textSecondary
                tooltip: (Audio.muted ? "Muted" : "Volume " + Math.round(Audio.volume * 100) + "%") + " · scroll to adjust · right click for actions"
                active: root.popupKind === "audio"
                onClicked: root.showAudio(audioButton)
                onSecondaryClicked: root.showActions(audioButton, "Audio", [
                    {label: Audio.muted ? "Unmute output" : "Mute output", icon: "volumeOff", run: () => Audio.toggleMute()},
                    {label: Audio.microphoneMuted ? "Unmute microphone" : "Mute microphone", icon: "mic", run: () => Audio.toggleMicrophone()},
                    {label: "Output settings", icon: "settings", run: () => root.launch(["pavucontrol", "-t", "3"])},
                    {label: "Input settings", icon: "mic", run: () => root.launch(["pavucontrol", "-t", "4"])}
                ])
                onScrolled: delta => Audio.setVolume(Audio.volume + (delta > 0 ? 0.05 : -0.05))
            }
            // iOS 27 battery (Percentage On): number cut out of a solid pill.
            IosBattery {
                bodyHeight: 13
            }
            // Clock: always in the same place, whatever the island is showing.
            Text {
                id: barClock
                anchors.verticalCenter: parent.verticalCenter
                leftPadding: 10
                rightPadding: 6
                text: Qt.formatDateTime(barTime.date, "HH:mm")
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                SystemClock { id: barTime; precision: SystemClock.Minutes }

            }
            // Power menu (quickshell/PowerPanel.qml), always last on the right.
            BarButton {
                icon: "power"
                tint: Theme.textSecondary
                tooltip: "Veille, hibernation, redémarrage, extinction"
                onClicked: root.launch(["qs", "-p", Quickshell.env("HOME") + "/.config/quickshell", "ipc", "call", "power", "toggle"])
            }

        }
    }
}
