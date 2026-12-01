import QtQuick
import Quickshell.Services.Pipewire
import "../components"
import "../services"
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: Lang.tr("Sound")
    subtitle: Lang.tr("Volume, output (speakers, headphones) and input (microphone).")

    readonly property var nodes: Pipewire.nodes.values
    readonly property var sinks: nodes.filter(n => n.audio && n.isSink && !n.isStream)
    readonly property var sources: nodes.filter(n => n.audio && !n.isSink && !n.isStream && !/monitor/i.test(n.name))
    readonly property var streams: nodes.filter(n => n.audio && n.isStream && n.isSink)
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource

    PwObjectTracker { objects: [page.sink, page.source].concat(page.streams).filter(o => o) }

    function nodeName(n) { return n ? (n.description || n.nickname || n.name) : "—" }
    function appName(n) { return n.properties["application.name"] || n.description || n.name }

    Group {
        title: Lang.tr("Output")
        SRow {
            label: Lang.tr("Volume")
            icon: page.sink && page.sink.audio && page.sink.audio.muted ? "\u{F075F}" : "\u{F057E}"
            iconColor: "#ff375f"
            Row {
                spacing: 10
                Slide {
                    anchors.verticalCenter: parent.verticalCenter
                    from: 0; to: 150; stepSize: 1; suffix: " %"
                    sliderWidth: 260
                    value: page.sink && page.sink.audio ? Math.round(page.sink.audio.volume * 100) : 0
                    onMoved: v => { if (page.sink && page.sink.audio) page.sink.audio.volume = v / 100 }
                }
                Toggle {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: page.sink && page.sink.audio ? !page.sink.audio.muted : false
                    onToggled: v => { if (page.sink && page.sink.audio) page.sink.audio.muted = !v }
                }
            }
        }
        SRow {
            label: Lang.tr("Output device")
            Combo {
                width: 320
                options: page.sinks.map(n => ({ label: page.nodeName(n), value: n.id }))
                current: page.sink ? page.sink.id : -1
                onPicked: v => Pipewire.preferredDefaultAudioSink = page.sinks.find(n => n.id === v)
            }
        }
        SRow {
            label: Lang.tr("Test sound")
            Btn { text: Lang.tr("Play"); icon: "\u{F040A}"; onClicked: Sh.detached(["pw-play", "/usr/share/sounds/freedesktop/stereo/audio-volume-change.oga"]) }
        }
    }

    Group {
        title: Lang.tr("Input")
        SRow {
            label: Lang.tr("Microphone")
            icon: page.source && page.source.audio && page.source.audio.muted ? "\u{F036D}" : "\u{F036C}"
            iconColor: "#ff9f0a"
            Row {
                spacing: 10
                Slide {
                    anchors.verticalCenter: parent.verticalCenter
                    from: 0; to: 150; stepSize: 1; suffix: " %"
                    sliderWidth: 260
                    value: page.source && page.source.audio ? Math.round(page.source.audio.volume * 100) : 0
                    onMoved: v => { if (page.source && page.source.audio) page.source.audio.volume = v / 100 }
                }
                Toggle {
                    anchors.verticalCenter: parent.verticalCenter
                    checked: page.source && page.source.audio ? !page.source.audio.muted : false
                    onToggled: v => { if (page.source && page.source.audio) page.source.audio.muted = !v }
                }
            }
        }
        SRow {
            label: Lang.tr("Input device")
            Combo {
                width: 320
                options: page.sources.map(n => ({ label: page.nodeName(n), value: n.id }))
                current: page.source ? page.source.id : -1
                onPicked: v => Pipewire.preferredDefaultAudioSource = page.sources.find(n => n.id === v)
            }
        }
    }

    Group {
        title: Lang.tr("Apps")
        footer: page.streams.length === 0 ? Lang.tr("No app is playing sound right now.") : ""
        Repeater {
            model: page.streams
            delegate: SRow {
                required property var modelData
                label: page.appName(modelData)
                hint: modelData.properties["media.name"] || ""
                icon: "\u{F075A}"
                iconColor: "#636366"
                Slide {
                    from: 0; to: 150; stepSize: 1; suffix: " %"
                    sliderWidth: 220
                    value: modelData.audio ? Math.round(modelData.audio.volume * 100) : 0
                    onMoved: v => { if (modelData.audio) modelData.audio.volume = v / 100 }
                }
            }
        }
    }

    Group {
        SRow {
            label: Lang.tr("Advanced mixer (pavucontrol)")
            hint: Lang.tr("Sound card profiles, left/right balance, ports.")
            clickable: true
            onClicked: Sh.detached(["pavucontrol"])
            Value { text: "›" }
        }
    }
}
