// Little equaliser bars shown while music plays. When the real sound level is available
// (`level` 0..1) the bars follow it, each with its own weight and wobble so they don't move
// as one block; otherwise they play a looping dance.
import QtQuick 2.15

Row {
    id: bars
    property bool active: false
    property real level: -1
    property color barColor: "white"
    property real pillScale: 1
    readonly property bool live: active && level >= 0

    spacing: Math.max(1, Math.round(2 * pillScale))
    height: Math.round(16 * pillScale)

    // Drives the per-bar wobble while following the real level.
    property real phase: 0
    Timer {
        interval: 50
        repeat: true
        running: bars.live
        onTriggered: bars.phase += 0.05
    }

    Repeater {
        model: [
            { steps: [9, 14, 5, 12], weight: 0.8, speed: 7.1 },
            { steps: [14, 6, 12, 8], weight: 1.0, speed: 5.3 },
            { steps: [6, 12, 15, 7], weight: 0.9, speed: 6.2 },
            { steps: [12, 7, 10, 15], weight: 0.7, speed: 8.4 },
        ]
        Rectangle {
            id: bar
            readonly property var spec: modelData
            readonly property real baseMin: Math.max(2, Math.round(3 * bars.pillScale))
            readonly property real liveHeight: {
                const wobble = 0.7 + 0.3 * Math.abs(Math.sin(bars.phase * spec.speed + index));
                return baseMin + Math.round(13 * bars.pillScale) * Math.min(1, Math.max(0, bars.level) * spec.weight * wobble * 1.1);
            }
            width: Math.max(2, Math.round(3 * bars.pillScale))
            height: baseMin
            radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            color: bars.barColor
            Behavior on color { ColorAnimation { duration: 400 } }

            states: State {
                when: bars.live
                PropertyChanges { target: bar; height: bar.liveHeight }
            }
            Behavior on height {
                enabled: bars.live
                NumberAnimation { duration: 70 }
            }

            Connections {
                target: bars
                function onActiveChanged() { if (!bars.active) bar.height = bar.baseMin; }
            }

            SequentialAnimation on height {
                running: bars.active && !bars.live
                loops: Animation.Infinite
                NumberAnimation { to: Math.round(bar.spec.steps[0] * bars.pillScale); duration: 190 + index * 23; easing.type: Easing.InOutSine }
                NumberAnimation { to: Math.round(bar.spec.steps[1] * bars.pillScale); duration: 210 + index * 17; easing.type: Easing.InOutSine }
                NumberAnimation { to: Math.round(bar.spec.steps[2] * bars.pillScale); duration: 170 + index * 29; easing.type: Easing.InOutSine }
                NumberAnimation { to: Math.round(bar.spec.steps[3] * bars.pillScale); duration: 230 + index * 11; easing.type: Easing.InOutSine }
            }
        }
    }
}
