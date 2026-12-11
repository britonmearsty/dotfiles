import QtQuick

Item {
    id: root

    property string mode: "volume"
    property real value: 0.5
    property bool muted: false
    property bool showing: false
    readonly property int hideDelay: 2500
    readonly property color accentColor: mode === "brightness" ? "#6ea8ff" : "#b56dff"
    readonly property color accentFill: mode === "brightness" ? "#6ea8ff" : "#b56dff"
    readonly property real clampedValue: Math.min(1, Math.max(0, value))

    function show() {
        showing = true
        hideTimer.restart()
    }

    Timer {
        id: hideTimer
        interval: root.hideDelay
        repeat: false
        onTriggered: root.showing = false
    }

    // Centered container
    Item {
        id: container
        anchors.centerIn: parent
        width: 300
        height: 48
        opacity: root.showing ? 1.0 : 0.0
        scale: root.showing ? 1.0 : 0.985

        Behavior on opacity {
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }

        // Semi-transparent background so compositor blur shows through
        Rectangle {
            anchors.fill: parent
            radius: 0
            color: "#551a1a1a"
            border.width: 1
            border.color: root.muted ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.45) : root.accentColor

            Behavior on border.color {
                ColorAnimation { duration: 140; easing.type: Easing.OutCubic }
            }

            Row {
                anchors.centerIn: parent
                spacing: 12

                Item {
                    width: 22
                    height: 22
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        anchors.centerIn: parent
                        text: {
                            if (root.mode === "brightness") return "\uf185"
                            if (root.muted) return "\uf026"
                            if (root.clampedValue > 0.5) return "\uf028"
                            if (root.clampedValue > 0.0) return "\uf027"
                            return "\uf026"
                        }
                        font.family: "Font Awesome 6 Free Solid"
                        font.pixelSize: 16
                        color: root.muted ? "#9a9a9a" : "#e6e6e6"

                        Behavior on color {
                            ColorAnimation { duration: 120 }
                        }
                    }
                }

                Rectangle {
                    id: track
                    width: 190
                    height: 6
                    radius: 0
                    color: "#33ffffff"
                    anchors.verticalCenter: parent.verticalCenter
                    clip: true

                    Rectangle {
                        width: track.width * root.clampedValue
                        height: parent.height
                        radius: 0
                        color: root.muted ? "#888888" : root.accentFill

                        Behavior on width {
                            NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                        }
                        Behavior on color {
                            ColorAnimation { duration: 140; easing.type: Easing.OutCubic }
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.muted ? "Muted" : (Math.round(root.clampedValue * 100) + "%")
                    font.pixelSize: 13
                    font.family: "sans-serif"
                    font.weight: Font.Medium
                    color: root.muted ? "#a0a0a0" : "#e0e0e0"
                    width: 46
                    horizontalAlignment: Text.AlignRight
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }
}
