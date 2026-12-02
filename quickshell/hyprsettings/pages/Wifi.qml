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

    Component.onCompleted: { L.Network.watch(); loadDetails(); hsLoadConfig(); hsRefresh() }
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

    // --- Personal hotspot (bin/hotspot.sh) ------------------------------------
    property var hs: ({})            // hotspot.sh status, parsed
    property bool hsBusy: false
    property string hsError: ""
    property string hsQr: ""
    property bool hsShowPw: false
    readonly property string hsScript: Sh.appDir + "/bin/hotspot.sh"
    readonly property bool hsOn: !!hs.active
    readonly property var hsUplink: (hs.uplink || "").split("|")   // device, type, connection

    function hsParse(out) {
        const o = { clients: [] }
        for (const l of out.split("\n")) {
            const i = l.indexOf("=")
            if (i <= 0) continue
            const k = l.slice(0, i), v = l.slice(i + 1)
            if (k === "client") { const p = v.split("|"); o.clients.push({ mac: p[0], signal: p[1], secs: parseInt(p[2]) || 0, ip: p[3] || "" }) }
            else o[k] = v
        }
        return o
    }
    function hsRefresh() {
        Sh.run([hsScript, "status"], out => {
            if (!page) return
            const wasOn = page.hsOn
            page.hs = page.hsParse(out)
            if (page.hsOn && !wasOn) page.hsLoadQr()
        })
    }
    function hsLoadConfig() {
        Sh.run([hsScript, "config"], out => {
            if (!page) return
            const o = page.hsParse(out)
            hsName.text = o.ssid || ""
            hsPass.text = o.pass || ""
        })
    }
    function hsLoadQr() {
        Sh.run([hsScript, "qr"], out => { if (page) page.hsQr = out.trim() !== "" ? "file://" + out.trim() + "?" + Date.now() : "" })
    }
    function hsStart(afterSetup) {
        page.hsBusy = true
        page.hsError = ""
        Sh.run([hsScript, "start"], (out, code) => {
            if (!page) return
            if (code === 3 && !afterSetup) {
                // First time with Wi-Fi connected: install the ap0 helper (password asked once).
                Sh.run([page.hsScript, "setup"], (o2, c2) => {
                    if (!page) return
                    if (c2 === 0) page.hsStart(true)
                    else { page.hsBusy = false; page.hsError = Lang.tr("Permission refused: the hotspot needs it once to run next to your Wi-Fi connection.") }
                })
                return
            }
            page.hsBusy = false
            if (code !== 0) {
                const msg = out.trim()
                page.hsError = /channel|frequency|band|not supported|No suitable/i.test(msg) && page.hs.wificonn
                    ? Lang.tr("The Wi-Fi card refused the hotspot on this channel. Connect to a 2.4 GHz network (or plug a cable) and try again.") + "\n" + msg
                    : (msg || Lang.tr("Couldn't start the hotspot."))
            } else {
                page.hsLoadQr()
            }
            page.hsRefresh()
        }, { HS_SSID: hsName.text, HS_PASS: hsPass.text })
    }
    function hsStop() {
        page.hsBusy = true
        Sh.run([hsScript, "stop"], () => { if (!page) return; page.hsBusy = false; page.hsQr = ""; page.hsRefresh() })
    }
    function hsNewPassword() {
        const a = "abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"
        let s = ""
        for (let i = 0; i < 12; i++) s += a[Math.floor(Math.random() * a.length)]
        hsPass.text = s
    }
    function hsSource() {
        const dev = hsUplink[0], type = hsUplink[1], name = hsUplink[2]
        if (!dev) return Lang.tr("No internet right now: devices can join but won't get online.")
        const f = parseInt(hs.freq) || 0
        if (type === "wifi") return Lang.trf("Wi-Fi “%1”", name) + (f ? "  ·  " + (f > 4000 ? "5 GHz" : "2.4 GHz") + ", " + Lang.trf("channel %1", f > 4000 ? (f - 5000) / 5 : (f - 2407) / 5) : "")
            + "  ·  " + Lang.tr("stays connected")
        if (type === "ethernet") return Lang.trf("Cable (%1)", dev)
        return dev + (name ? " (" + name + ")" : "")
    }
    function hsDuration(s) { return s >= 3600 ? Math.floor(s / 3600) + " h " + Math.floor(s % 3600 / 60) + " min" : s >= 60 ? Math.floor(s / 60) + " min" : s + " s" }

    Timer { interval: 3000; running: true; repeat: true; onTriggered: page.hsRefresh() }

    Group {
        title: Lang.tr("Personal hotspot")
        SRow {
            label: Lang.tr("Personal hotspot")
            icon: "\u{F0003}"
            iconColor: Theme.green
            hint: page.hsBusy ? (page.hsOn ? Lang.tr("Stopping…") : Lang.tr("Starting…"))
                : page.hsOn ? Lang.trf("“%1” is on", page.hs.ssid) + "  ·  " + (page.hs.clients.length === 1 ? Lang.tr("1 device") : Lang.trf("%1 devices", page.hs.clients.length))
                : Lang.tr("Share this computer's internet (Wi-Fi or cable) with your phone or other devices.")
            Toggle {
                checked: page.hsOn
                enabled: !page.hsBusy && (page.hsOn || (hsName.text !== "" && hsPass.text.length >= 8))
                onToggled: v => v ? page.hsStart(false) : page.hsStop()
            }
        }
        SRow {
            label: Lang.tr("Internet source")
            hint: page.hsSource()
            icon: page.hsUplink[1] === "ethernet" ? "\u{F0200}" : page.hsUplink[1] === "wifi" ? "\u{F05A9}" : "\u{F05AA}"
            iconColor: page.hsUplink[0] ? "#0a84ff" : "#636366"
        }
        SRow {
            label: Lang.tr("Network name")
            enabled: !page.hsOn && !page.hsBusy
            Field { id: hsName; width: 240; placeholder: Lang.tr("Network name (SSID)") }
        }
        SRow {
            label: Lang.tr("Password")
            hint: hsPass.text.length < 8 ? Lang.tr("At least 8 characters.") : ""
            enabled: !page.hsOn && !page.hsBusy
            Row {
                spacing: 8
                Field { id: hsPass; width: 180; password: !page.hsShowPw; placeholder: Lang.tr("Password") }
                Btn { icon: page.hsShowPw ? "\u{F0209}" : "\u{F0208}"; onClicked: page.hsShowPw = !page.hsShowPw }
                Btn { icon: "\u{F0450}"; onClicked: page.hsNewPassword() }
            }
        }
        Item {
            visible: page.hsOn && page.hsQr !== ""
            width: parent.width
            height: visible ? 176 : 0
            Rectangle {
                id: qrBox
                x: 52
                anchors.verticalCenter: parent.verticalCenter
                width: 152; height: 152; radius: 10
                color: "white"
                Image {
                    anchors.fill: parent
                    anchors.margins: 8
                    source: page.hsQr
                    sourceSize: Qt.size(272, 272)
                    smooth: false
                    cache: false
                }
            }
            Column {
                anchors.left: qrBox.right
                anchors.leftMargin: 18
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Text { text: Lang.tr("Scan with a phone camera to join."); color: Theme.text; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold; wrapMode: Text.Wrap; width: parent.width }
                Text {
                    text: Lang.trf("Network “%1”", page.hs.ssid || "") + "\n" + (page.hs.band === "a" ? "5 GHz" : "2.4 GHz")
                        + (page.hs.ip ? "  ·  " + Lang.trf("gateway %1", page.hs.ip.split("/")[0]) : "")
                        + (page.hs.active === "ap0" ? "\n" + Lang.tr("Runs next to your Wi-Fi connection, on the same channel.") : "")
                    color: Theme.textSecondary; font.family: Theme.fontFamily; font.pixelSize: 12; wrapMode: Text.Wrap; width: parent.width
                }
            }
        }
        Repeater {
            model: page.hsOn ? page.hs.clients : []
            delegate: SRow {
                required property var modelData
                label: modelData.ip || modelData.mac
                hint: (modelData.ip ? modelData.mac + "  ·  " : "") + Lang.trf("connected for %1", page.hsDuration(modelData.secs))
                icon: "\u{F011C}"
                iconColor: "#0a84ff"
                Value { text: modelData.signal ? modelData.signal + " dBm" : "" }
            }
        }
    }
    Note {
        text: page.hsError
        kind: "error"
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
