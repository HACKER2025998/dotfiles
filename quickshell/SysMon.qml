pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Live system stats for the right-edge panel and the SUPER+I dashboard.
// Samples only while one of them is open (watchers > 0), once a second.
Singleton {
    id: mon

    property int watchers: 0
    readonly property int historyLength: 48

    property real cpu: 0                 // %
    property var cores: []               // % per logical CPU
    property real freqGHz: 0             // average current frequency
    property real temp: 0                // °C, 0 if unknown
    property real memTotal: 0            // bytes
    property real memUsed: 0
    property real memCached: 0
    property real swapTotal: 0
    property real swapUsed: 0
    property var swaps: []               // [{ name, type, size, used }]
    property real uptime: 0              // seconds
    property string load: ""
    property real downRate: 0            // bytes/s
    property real upRate: 0

    readonly property real mem: memTotal > 0 ? memUsed / memTotal * 100 : 0
    readonly property real swap: swapTotal > 0 ? swapUsed / swapTotal * 100 : 0

    property var cpuHistory: []
    property var memHistory: []
    property var swapHistory: []
    property var netHistory: []

    property var prevCpu: null
    property var prevNet: null
    property double prevTime: 0

    function gib(b) { return (b / 1073741824).toFixed(b >= 10 * 1073741824 ? 1 : 2) + " GiB" }
    function rate(b) {
        if (b >= 1048576) return (b / 1048576).toFixed(1) + " MB/s"
        if (b >= 1024) return (b / 1024).toFixed(0) + " KB/s"
        return Math.round(b) + " B/s"
    }
    function duration(s) {
        var d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60)
        return (d > 0 ? d + "d " : "") + (d > 0 || h > 0 ? h + "h " : "") + m + "m"
    }

    function push(list, v) { return list.slice(-(historyLength - 1)).concat([v]) }

    readonly property string script: [
        "grep '^cpu' /proc/stat",
        "awk '/^(MemTotal|MemAvailable|Cached|SReclaimable|SwapTotal|SwapFree):/{print \"m\", $1, $2}' /proc/meminfo",
        "awk 'NR>1{print \"s\", $1, $2, $3, $4}' /proc/swaps",
        "awk '{print \"u\", $1}' /proc/uptime",
        "awk '{print \"l\", $1, $2, $3}' /proc/loadavg",
        "awk '{s+=$1; n++} END{if(n) print \"f\", s/n}' /sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq 2>/dev/null",
        "awk 'NR>2{sub(\":\",\" \"); if($1!=\"lo\" && $1 !~ /^(vmnet|docker|br-|veth|virbr)/){rx+=$2; tx+=$10}} END{print \"n\", rx, tx}' /proc/net/dev",
        "echo t $(sh " + Quickshell.shellDir + "/scripts/cpu-temp.sh)"
    ].join("; ")

    function ingest(text) {
        var now = Date.now()
        var cpuLines = {}, m = {}, sw = []
        var lines = text.trim().split("\n")
        for (var i = 0; i < lines.length; i++) {
            var p = lines[i].trim().split(/\s+/)
            var k = p[0]
            if (k.indexOf("cpu") === 0) {
                var vals = p.slice(1, 9).map(Number)
                var total = vals.reduce((a, b) => a + b, 0)
                cpuLines[k] = [total, vals[3] + vals[4]]
            } else if (k === "m") m[p[1].replace(":", "")] = Number(p[2]) * 1024
            else if (k === "s") sw.push({ name: p[1], type: p[2], size: Number(p[3]) * 1024, used: Number(p[4]) * 1024 })
            else if (k === "u") uptime = Number(p[1])
            else if (k === "l") load = p.slice(1).join("  ")
            else if (k === "f") freqGHz = Number(p[1]) / 1e6
            else if (k === "t") temp = Number(p[1]) / 1000
            else if (k === "n") {
                var net = [Number(p[1]), Number(p[2])]
                if (prevNet && prevTime > 0) {
                    var sec = Math.max(0.001, (now - prevTime) / 1000)
                    downRate = Math.max(0, (net[0] - prevNet[0]) / sec)
                    upRate = Math.max(0, (net[1] - prevNet[1]) / sec)
                }
                prevNet = net
            }
        }

        if (m.MemTotal) {
            memTotal = m.MemTotal
            memUsed = m.MemTotal - (m.MemAvailable || 0)
            memCached = (m.Cached || 0) + (m.SReclaimable || 0)
            swapTotal = m.SwapTotal || 0
            swapUsed = (m.SwapTotal || 0) - (m.SwapFree || 0)
        }
        swaps = sw

        if (prevCpu) {
            var usage = k => {
                var a = cpuLines[k], b = prevCpu[k]
                if (!a || !b) return 0
                var dt = a[0] - b[0]
                return dt > 0 ? Math.max(0, Math.min(100, (1 - (a[1] - b[1]) / dt) * 100)) : 0
            }
            cpu = usage("cpu")
            var list = []
            for (var n = 0; cpuLines["cpu" + n]; n++) list.push(usage("cpu" + n))
            cores = list
        }
        prevCpu = cpuLines
        prevTime = now

        cpuHistory = push(cpuHistory, cpu)
        memHistory = push(memHistory, mem)
        swapHistory = push(swapHistory, swap)
        netHistory = push(netHistory, downRate + upRate)
    }

    Process {
        id: sampler
        command: ["sh", "-c", mon.script]
        stdout: StdioCollector { onStreamFinished: mon.ingest(this.text) }
    }

    Timer {
        interval: 1000
        running: mon.watchers > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!sampler.running) sampler.running = true
    }
}
