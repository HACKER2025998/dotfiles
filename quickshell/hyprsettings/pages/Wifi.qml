import QtQuick
import "../components"
import "../services"
import "../island/services" as L
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: "Wi-Fi"
    subtitle: Lang.tr("Pick a wireless network. Passwords are kept by NetworkManager.")

    property string asking: ""          // SSID whose password field is open
    property var details: ({})         // IP, gateway, DNS of the current connection
    property var frozen: []             // list kept still while a password is typed
    readonly property var nets: asking !== "" ? frozen : L.Network.networks
    readonly property var active: L.Network.networks.find(n => n.active)
    property bool hiddenOpen: false

    function bars(sig) { return sig >= 67 ? "\u{F0928}" : sig >= 34 ? "\u{F0925}" : sig >= 10 ? "\u{F0922}" : "\u{F091F}" }
    function pick(n) {
        if (n.active) return
        if (n.known || !n.secure) { page.asking = ""; L.Network.connect(n, "", "") }
        else { page.frozen = L.Network.networks; page.asking = n.ssid }
    }
    function loadDetails() {
        Sh.script("nmcli -t -f IP4.ADDRESS,IP4.GATEWAY,IP4.DNS device show $(nmcli -t -f DEVICE,TYPE device | awk -F: '$2==\"wifi\"{print $1; exit}') 2>/dev/null", [], out => {
            const o = {}
            for (const l of out.split("\n")) { const i = l.indexOf(":"); if (i > 0 && !(l.slice(0, i).replace(/\[\d+\]/, "") in o)) o[l.slice(0, i).replace(/\[\d+\]/, "")] = l.slice(i + 1) }
            if (!page) return
            page.details = o
        })
    }

    Component.onCompleted: { L.Network.watch(); loadDetails() }
    Component.onDestruction: L.Network.unwatch()
    Connections {
        target: L.Network
        function onConnectingChanged() { if (L.Network.connecting === "") { page.loadDetails(); if (L.Network.error === "") page.asking = "" } }
    }
    Timer { interval: 10000; running: true; repeat: true; onTriggered: L.Network.scan(true) }

    Group {
        SRow {
            label: "Wi-Fi"
            icon: "\u{F05A9}"
            iconColor: "#0a84ff"
            hint: !L.Network.wifiEnabled ? Lang.tr("Off") : page.active ? Lang.trf("Connected to “%1”", page.active.ssid) : Lang.tr("Not connected")
            Toggle { checked: L.Network.wifiEnabled; onToggled: v => L.Network.setWifi(v) }
        }
        SRow {
            visible: !!page.active
            label: page.active ? page.active.ssid : ""
            hint: page.details["IP4.ADDRESS"] ? page.details["IP4.ADDRESS"] + "  ·  " + Lang.tr("gateway") + " " + (page.details["IP4.GATEWAY"] || "—") + "  ·  DNS " + (page.details["IP4.DNS"] || "—") : ""
            icon: page.active ? page.bars(page.active.signal) : ""
            iconColor: Theme.green
            Row {
                spacing: 8
                Btn { text: Lang.tr("Disconnect"); onClicked: L.Network.disconnect(page.active) }
                Btn {
                    text: Lang.tr("Forget")
                    kind: "danger"
                    onClicked: { const s = page.active.ssid; L.Network.disconnect(page.active); Sh.run(["nmcli", "connection", "delete", "id", s], () => L.Network.scan(true)) }
                }
            }
        }
    }

    Note {
        text: L.Network.error !== "" ? (L.Network.error === "Wrong password" ? Lang.trf("Wrong password for “%1”.", L.Network.failedSsid)
            : L.Network.error === "Couldn't connect" ? Lang.trf("Couldn't connect to “%1”.", L.Network.failedSsid) : Lang.tr(L.Network.error)) : ""
        kind: "error"
    }
    Note {
        visible: L.Network.portal
        text: L.Network.portal ? Lang.tr("This network asks you to sign in from the browser.") : ""
        kind: "warn"
    }

    Group {
        visible: L.Network.wifiEnabled
        title: (L.Network.scanning ? Lang.tr("Looking for networks…") : Lang.tr("Available networks")) + "  ·  " + page.nets.filter(n => !n.active).length
        Repeater {
            model: page.nets.filter(n => !n.active)
            delegate: Column {
                id: netRow
                required property var modelData
                width: parent ? parent.width : 400
                SRow {
                    label: netRow.modelData.ssid
                    hint: (netRow.modelData.known ? Lang.tr("Saved") + " · " : "") + (netRow.modelData.secure ? netRow.modelData.security : Lang.tr("Open, no password"))
                    icon: page.bars(netRow.modelData.signal)
                    iconColor: netRow.modelData.known ? "#0a84ff" : "#636366"
                    clickable: true
                    onClicked: page.pick(netRow.modelData)
                    Row {
                        spacing: 8
                        Value {
                            anchors.verticalCenter: parent.verticalCenter
                            text: L.Network.connecting === netRow.modelData.ssid ? Lang.tr("Connecting…") : netRow.modelData.signal + " %"
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: netRow.modelData.secure
                            text: "\u{F033E}"
                            color: Theme.textTertiary
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 13
                        }
                        Btn {
                            visible: netRow.modelData.known
                            text: Lang.tr("Forget")
                            onClicked: Sh.run(["nmcli", "connection", "delete", "id", netRow.modelData.ssid], () => L.Network.scan(true))
                        }
                    }
                }
                Item {
                    visible: page.asking === netRow.modelData.ssid
                    width: parent.width
                    height: visible ? 52 : 0
                    Row {
                        x: 52
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        Field {
                            id: user
                            visible: netRow.modelData.enterprise
                            width: 160
                            placeholder: Lang.tr("Username")
                        }
                        Field {
                            id: pw
                            width: 240
                            password: !showPw.on
                            placeholder: Lang.tr("Password")
                            onAccepted: go.clicked()
                            Component.onCompleted: if (page.asking === netRow.modelData.ssid) input.forceActiveFocus()
                        }
                        Btn {
                            id: showPw
                            property bool on: false
                            icon: on ? "\u{F0209}" : "\u{F0208}"
                            onClicked: on = !on
                        }
                        Btn {
                            id: go
                            text: Lang.tr("Join")
                            kind: "primary"
                            busy: L.Network.connecting === netRow.modelData.ssid
                            enabled: pw.text.length >= 8 || netRow.modelData.enterprise
                            onClicked: L.Network.connect(netRow.modelData, pw.text, user.text)
                        }
                        Btn { text: Lang.tr("Cancel"); onClicked: { pw.input.focus = false; page.asking = "" } }
                    }
                }
            }
        }
    }

    Group {
        visible: L.Network.wifiEnabled
        SRow {
            label: Lang.tr("Hidden network…")
            hint: Lang.tr("Join a network that doesn't broadcast its name.")
            clickable: true
            onClicked: page.hiddenOpen = !page.hiddenOpen
            Btn { text: Lang.tr("Refresh"); icon: "\u{F0450}"; busy: L.Network.scanning; onClicked: L.Network.scan(true) }
        }
        Item {
            visible: page.hiddenOpen
            width: parent.width
            height: visible ? 54 : 0
            Row {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Field { id: hSsid; width: 200; placeholder: Lang.tr("Network name (SSID)") }
                Field { id: hPw; width: 200; password: true; placeholder: Lang.tr("Password (empty if open)") }
                Btn {
                    text: Lang.tr("Join")
                    kind: "primary"
                    enabled: hSsid.text !== ""
                    onClicked: {
                        const n = { ssid: hSsid.text, known: false, secure: hPw.text !== "", enterprise: false, security: "WPA2" }
                        if (!n.secure) Sh.run(["nmcli", "device", "wifi", "connect", n.ssid, "hidden", "yes"], () => L.Network.scan(true))
                        else L.Network.connect(n, hPw.text, "")
                        hPw.text = ""
                        page.hiddenOpen = false
                    }
                }
            }
        }
        SRow {
            label: Lang.tr("Advanced settings (nm-connection-editor)")
            hint: Lang.tr("Static IP, DNS, proxy, connection sharing…")
            clickable: true
            onClicked: Sh.detached(["sh", "-c", "command -v nm-connection-editor >/dev/null && exec nm-connection-editor || exec kitty nmtui"])
            Value { text: "›" }
        }
    }
}
