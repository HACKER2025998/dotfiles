import QtQuick
import "../components"
import "../services"
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: Lang.tr("Network")
    subtitle: Lang.tr("Every connection: cable, Wi-Fi, VPN, sharing. Airplane mode turns every radio off.")

    property var devices: []      // {device, type, state, connection}
    property var conns: []        // {name, uuid, type, device, active}
    property bool airplane: false
    property string publicIp: ""
    property bool online: false

    // nmcli -t output: fields split on ":" except escaped "\\:".
    function terse(line) {
        const out = []; let cur = ""
        for (let i = 0; i < line.length; i++) {
            const ch = line[i]
            if (ch === "\\" && i + 1 < line.length) { cur += line[++i]; continue }
            if (ch === ":") { out.push(cur); cur = ""; continue }
            cur += ch
        }
        out.push(cur)
        return out
    }
    function load() {
        Sh.run(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device"], out => {
            page.devices = out.trim().split("\n").filter(l => l).map(l => {
                const f = page.terse(l)
                return { device: f[0], type: f[1], state: f[2], connection: f[3] || "" }
            }).filter(d => !["loopback", "bridge", "tun", "veth", "wifi-p2p"].includes(d.type) || d.connection !== "")
        })
        Sh.run(["nmcli", "-t", "-f", "NAME,UUID,TYPE,DEVICE,ACTIVE", "connection", "show"], out => {
            page.conns = out.trim().split("\n").filter(l => l).map(l => {
                const f = page.terse(l)
                return { name: f[0], uuid: f[1], type: f[2], device: f[3], active: f[4] === "yes" }
            }).filter(c => c.type !== "loopback" && !/^(docker|br-|virbr|veth)/.test(c.device) && !/^(docker|br-|virbr)/.test(c.name))
        })
        Sh.script("nmcli radio all | tail -1; nmcli networking connectivity", [], out => {
            const l = out.trim().split("\n")
            page.airplane = ((l[0] || "").split(/\s+/)[1] || "") !== "enabled"
            page.online = (l[1] || "").trim() === "full"
        })
    }
    function typeName(t) {
        const n = ({ "802-11-wireless": "Wi-Fi", wifi: "Wi-Fi", "802-3-ethernet": "Cable (Ethernet)", ethernet: "Cable (Ethernet)",
                  vpn: "VPN", wireguard: "WireGuard", bridge: "Bridge", tun: "Tunnel", gsm: "Mobile", bluetooth: "Bluetooth" })[t]
        return n ? Lang.tr(n) : t
    }
    function iconOf(t) {
        return /wireless|wifi/.test(t) ? "\u{F05A9}" : /ethernet/.test(t) ? "\u{F0200}" : /vpn|wireguard/.test(t) ? "\u{F0582}" : /bluetooth/.test(t) ? "\u{F00AF}" : "\u{F0317}"
    }
    function toggleConn(c) {
        Sh.run(["nmcli", "connection", c.active ? "down" : "up", "uuid", c.uuid], (o, code, err) => {
            if (code !== 0) Sh.notify(Lang.tr("Network"), err.trim().split("\n").pop())
            load()
        })
    }
    function setAirplane(on) {
        Sh.script(on ? "nmcli radio all off; rfkill block bluetooth" : "nmcli radio all on; rfkill unblock bluetooth", [], () => reload.restart())
        page.airplane = on
    }

    Component.onCompleted: load()
    Timer { id: reload; interval: 1500; onTriggered: page.load() }
    Timer { interval: 5000; running: true; repeat: true; onTriggered: page.load() }

    Group {
        SRow {
            label: Lang.tr("Airplane mode")
            hint: Lang.tr("Turns Wi-Fi and Bluetooth off.")
            icon: "\u{F001D}"
            iconColor: "#ff9f0a"
            Toggle { checked: page.airplane; onToggled: v => page.setAirplane(v) }
        }
        SRow {
            label: "Internet"
            icon: "\u{F059F}"
            iconColor: page.online ? Theme.green : Theme.red
            hint: page.publicIp !== "" ? Lang.trf("Public address: %1", Lang.tr(page.publicIp)) : ""
            Row {
                spacing: 8
                Value { anchors.verticalCenter: parent.verticalCenter; text: page.online ? Lang.tr("Connected") : Lang.tr("No Internet access") }
                Btn {
                    text: Lang.tr("Public IP")
                    onClicked: Sh.run(["curl", "-s", "--max-time", "5", "https://ifconfig.me"], out => page.publicIp = out.trim() || "unavailable")
                }
            }
        }
    }

    Group {
        title: Lang.tr("Interfaces")
        Repeater {
            model: page.devices.filter(d => ["wifi", "ethernet", "gsm", "bt"].includes(d.type) || (d.connection !== "" && d.type !== "loopback" && !/^(docker|br-|veth|virbr)/.test(d.device)))
            delegate: SRow {
                required property var modelData
                label: page.typeName(modelData.type) + "  ·  " + modelData.device
                hint: modelData.connection !== "" ? modelData.connection : modelData.state === "unavailable" ? Lang.tr("Cable unplugged or radio off") : Lang.tr("Not connected")
                icon: page.iconOf(modelData.type)
                iconColor: /^connected/.test(modelData.state) ? "#0a84ff" : "#636366"
                Value { text: /^connected/.test(modelData.state) ? Lang.tr("Connected") : modelData.state === "disconnected" ? Lang.tr("Disconnected") : modelData.state === "unavailable" ? Lang.tr("Unavailable") : modelData.state === "unmanaged" ? Lang.tr("Unmanaged") : modelData.state }
            }
        }
    }

    Group {
        title: Lang.tr("Saved connections")
        footer: Lang.tr("VPNs are imported in the advanced settings (.ovpn files, WireGuard…).")
        Repeater {
            model: page.conns.filter(c => !/wireless/.test(c.type) || c.active)
            delegate: SRow {
                required property var modelData
                label: modelData.name
                hint: page.typeName(modelData.type) + (modelData.active ? " · " + Lang.trf("active on %1", modelData.device) : "")
                icon: page.iconOf(modelData.type)
                iconColor: modelData.active ? "#0a84ff" : "#636366"
                Toggle { checked: modelData.active; onToggled: page.toggleConn(modelData) }
            }
        }
        SRow {
            label: Lang.tr("Advanced settings")
            hint: Lang.tr("Static IP, DNS, VPN, proxy, Wi-Fi hotspot…")
            clickable: true
            onClicked: Sh.detached(["sh", "-c", "command -v nm-connection-editor >/dev/null && exec nm-connection-editor || exec kitty nmtui"])
            Value { text: "›" }
        }
    }
}
