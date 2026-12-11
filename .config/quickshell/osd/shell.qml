import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire

PanelWindow {
    id: osdRoot

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors.bottom: true
    exclusiveZone: 0
    focusable: false
    aboveWindows: true
    margins.bottom: 24

    implicitWidth: 300
    implicitHeight: 56

    color: "transparent"

    // Display-only surface: unmap it when idle and keep an empty input
    // region so it can never intercept clicks meant for windows below.
    visible: osd.showing
    mask: Region {
        intersection: Intersection.Subtract
        x: 0
        y: 0
        width: osdRoot.width
        height: osdRoot.height
    }

    OSD {
        id: osd
        anchors.fill: parent
    }

    // Bind the default sink so audio.volume / audio.muted are valid
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink]
    }

    // IPC — brightness only; volume/mute are driven by PipeWire below
    IpcHandler {
        target: "osd"

        function showBrightness(value: real): void {
            osd.value = value
            osd.mode = "brightness"
            osd.muted = false
            osd.show()
        }
    }

    // Single source of truth for volume/mute: PipeWire change notifications
    property real lastVolume: -1
    property bool lastMuted: false
    property bool mutedKnown: false
    // Ignore the initial PipeWire state dump (and anything right after launch)
    // so the OSD doesn't pop up on startup. Only later changes are shown.
    property bool ready: false

    Timer {
        id: startupTimer
        interval: 800
        running: true
        repeat: false
        onTriggered: {
            // Remember the current state so only *future* changes trigger the OSD.
            var sink = Pipewire.defaultAudioSink
            if (sink) {
                lastVolume = sink.audio.volume
                lastMuted = sink.audio.muted
                mutedKnown = true
            }
            osdRoot.ready = true
        }
    }

    Connections {
        target: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null
        function onVolumeChanged() {
            if (!Pipewire.defaultAudioSink) return
            var audio = Pipewire.defaultAudioSink.audio
            var vol = audio.volume
            // First observation is just the current state, never a change.
            if (lastVolume < 0) {
                lastVolume = vol
                lastMuted = audio.muted
                mutedKnown = true
                return
            }
            if (Math.abs(vol - lastVolume) < 0.001) return
            lastVolume = vol
            lastMuted = audio.muted
            mutedKnown = true
            if (!ready) return
            osd.value = vol
            osd.muted = audio.muted
            osd.mode = "volume"
            osd.show()
        }
        function onMutedChanged() {
            if (!Pipewire.defaultAudioSink) return
            var audio = Pipewire.defaultAudioSink.audio
            if (!mutedKnown) {
                mutedKnown = true
                lastMuted = audio.muted
                return
            }
            if (audio.muted === lastMuted) return
            lastMuted = audio.muted
            lastVolume = audio.volume
            if (!ready) return
            osd.value = audio.volume
            osd.muted = audio.muted
            osd.mode = "volume"
            osd.show()
        }
    }

    // Brightness via IPC only (sysfs doesn't emit inotify events)
}
