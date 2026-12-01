import QtQuick
import Quickshell.Bluetooth as Bluez
import "../components"
import "../services"
import "../island/services" as L
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: "Bluetooth"
    subtitle: Lang.tr("Headphones, speakers, mice, controllers. Click a device to connect it.")

    readonly property var adapter: L.Bluetooth.adapter
    readonly property var devices: L.Bluetooth.devices.filter(d => d.adapter === adapter)
        .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || ((a.name || "").localeCompare(b.name || "")))
    readonly property var mine: devices.filter(d => d.paired || d.connected)
    readonly property var nearby: devices.filter(d => !d.paired && !d.connected && (d.name || "") !== "")

    function iconFor(d) {
        const i = (d.icon || "").toLowerCase()
        if (i.includes("audio-head")) return "\u{F02CB}"
        if (i.includes("audio") || i.includes("speaker")) return "\u{F04C3}"
        if (i.includes("mouse")) return "\u{F037D}"
        if (i.includes("keyboard")) return "\u{F030C}"
        if (i.includes("phone")) return "\u{F011C}"
        if (i.includes("game") || i.includes("joystick")) return "\u{F02B4}"
        if (i.includes("computer")) return "\u{F0322}"
        return "\u{F00AF}"
    }
    function state(d) {
        if (d.pairing) return Lang.tr("Pairing…")
        if (d.state === Bluez.BluetoothDeviceState.Connecting) return Lang.tr("Connecting…")
        if (d.state === Bluez.BluetoothDeviceState.Disconnecting) return Lang.tr("Disconnecting…")
        if (d.connected) return Lang.tr("Connected") + (d.batteryAvailable ? " · " + Lang.trf("battery %1 %", Math.round(d.battery * 100)) : "")
        if (d.paired) return Lang.tr("Paired, not connected")
        return Lang.tr("Click to pair")
    }
    function activate(d) {
        if (d.connected) d.disconnect()
        else if (d.paired) d.connect()
        else { d.trusted = true; d.pair() }
    }
    function startScan() { if (adapter && adapter.enabled && !adapter.discovering) adapter.discovering = true }

    Component.onCompleted: startScan()
    Component.onDestruction: if (adapter && adapter.discovering) adapter.discovering = false
    Connections {
        target: page.adapter
        ignoreUnknownSignals: true
        function onEnabledChanged() { page.startScan() }
    }
    // Connect right after a pairing succeeds.
    Instantiator {
        model: page.nearby
        delegate: Connections {
            required property var modelData
            target: modelData
            function onPairedChanged() { if (modelData.paired) modelData.connect() }
        }
    }

    Note {
        visible: !L.Bluetooth.available
        text: visible ? Lang.tr("No Bluetooth adapter found (is the bluetooth service running?).") : ""
        kind: "warn"
    }

    Group {
        visible: L.Bluetooth.available
        SRow {
            label: "Bluetooth"
            icon: "\u{F00AF}"
            iconColor: "#0a84ff"
            hint: page.adapter && page.adapter.state === Bluez.BluetoothAdapterState.Blocked ? Lang.tr("Blocked (airplane mode?)")
                : L.Bluetooth.enabled ? Lang.trf("Visible as “%1”", page.adapter ? page.adapter.name : "") : Lang.tr("Off")
            Toggle {
                checked: L.Bluetooth.enabled
                onToggled: v => {
                    if (!page.adapter) return
                    if (v && page.adapter.state === Bluez.BluetoothAdapterState.Blocked)
                        Sh.run(["rfkill", "unblock", "bluetooth"], () => page.adapter.enabled = true)
                    else page.adapter.enabled = v
                }
            }
        }
        SRow {
            visible: L.Bluetooth.enabled
            label: Lang.tr("Visible to other devices")
            hint: Lang.tr("So a phone can find this computer.")
            Toggle {
                checked: page.adapter ? page.adapter.discoverable : false
                onToggled: v => { if (page.adapter) page.adapter.discoverable = v }
            }
        }
    }

    Group {
        visible: L.Bluetooth.enabled
        title: Lang.tr("My devices")
        footer: page.mine.length === 0 ? Lang.tr("No paired devices yet.") : ""
        Repeater {
            model: page.mine
            delegate: SRow {
                required property var modelData
                label: modelData.name || modelData.deviceName || modelData.address
                hint: page.state(modelData)
                icon: page.iconFor(modelData)
                iconColor: modelData.connected ? "#0a84ff" : "#636366"
                clickable: true
                onClicked: page.activate(modelData)
                Row {
                    spacing: 8
                    Btn { text: modelData.connected ? Lang.tr("Disconnect") : Lang.tr("Connect"); onClicked: page.activate(modelData) }
                    Btn { text: Lang.tr("Forget"); kind: "danger"; onClicked: modelData.forget() }
                }
            }
        }
    }

    Group {
        visible: L.Bluetooth.enabled
        title: page.adapter && page.adapter.discovering ? Lang.tr("Nearby devices · searching…") : Lang.tr("Nearby devices")
        footer: Lang.tr("Put the device in pairing mode (often a long press on its button), then click it.")
        Repeater {
            model: page.nearby
            delegate: SRow {
                required property var modelData
                label: modelData.name || modelData.address
                hint: page.state(modelData)
                icon: page.iconFor(modelData)
                iconColor: "#636366"
                clickable: true
                onClicked: page.activate(modelData)
                Btn { text: Lang.tr("Pair"); kind: "primary"; busy: modelData.pairing; onClicked: page.activate(modelData) }
            }
        }
        SRow {
            label: Lang.tr("Search again")
            clickable: true
            onClicked: { if (page.adapter) { page.adapter.discovering = false; page.startScan() } }
            Btn { text: Lang.tr("Search"); icon: "\u{F0450}"; busy: page.adapter ? page.adapter.discovering : false; onClicked: { page.adapter.discovering = false; page.startScan() } }
        }
    }

    Group {
        SRow {
            label: Lang.tr("Full Bluetooth manager (blueman)")
            hint: Lang.tr("File transfer, audio profiles, trusted devices.")
            clickable: true
            onClicked: Sh.detached(["blueman-manager"])
            Value { text: "›" }
        }
    }
}
