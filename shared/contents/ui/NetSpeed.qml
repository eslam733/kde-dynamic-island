import QtQuick 2.15

Item {
    id: net
    visible: false

    property var run: null
    property bool enabled: true
    property real threshold: 1048576
    property bool downloading: false
    readonly property real bytesPerSecond: smoothedSpeed
    readonly property string speedText: formatSpeed(smoothedSpeed)

    property real smoothedSpeed: 0
    property real previousBytes: 0
    property real previousTime: 0
    property bool hasSample: false
    property int highSamples: 0
    property int lowSamples: 0

    function formatSpeed(bytes) {
        if (bytes < 1024) {
            return Math.round(bytes) + " B/s"
        }
        if (bytes < 1048576) {
            return Math.round(bytes / 1024) + " KB/s"
        }
        if (bytes < 1073741824) {
            return (bytes / 1048576).toFixed(1) + " MB/s"
        }
        if (bytes < 1099511627776) {
            return (bytes / 1073741824).toFixed(1) + " GB/s"
        }
        return (bytes / 1099511627776).toFixed(1) + " TB/s"
    }

    function interfaceIgnored(name) {
        return name === "lo" || name.indexOf("docker") === 0 ||
               name.indexOf("br-") === 0 || name.indexOf("veth") === 0 ||
               name.indexOf("virbr") === 0 || name.indexOf("tun") === 0 ||
               name.indexOf("tap") === 0 || name.indexOf("wg") === 0
    }

    function reset() {
        smoothedSpeed = 0
        previousBytes = 0
        previousTime = 0
        hasSample = false
        highSamples = 0
        lowSamples = 0
        downloading = false
    }

    function poll() {
        if (!net.enabled || typeof net.run !== "function") {
            return
        }

        net.run("cat /proc/net/dev", function(stdout) {
            var lines = String(stdout || "").split("\n")
            var total = 0
            for (var i = 0; i < lines.length; i++) {
                var colon = lines[i].indexOf(":")
                if (colon < 0) {
                    continue
                }
                var name = lines[i].substring(0, colon).trim()
                if (interfaceIgnored(name)) {
                    continue
                }
                var fields = lines[i].substring(colon + 1).trim().split(/\s+/)
                var received = Number(fields[0])
                if (!isNaN(received) && received >= 0) {
                    total += received
                }
            }

            var now = Date.now()
            if (!hasSample) {
                previousBytes = total
                previousTime = now
                hasSample = true
                return
            }

            var elapsed = now - previousTime
            var delta = total - previousBytes
            previousBytes = total
            previousTime = now
            if (elapsed <= 0 || delta < 0) {
                return
            }

            // Half-weight smoothing makes the indicator responsive without flicker.
            var instantSpeed = delta * 1000 / elapsed
            smoothedSpeed = smoothedSpeed * 0.5 + instantSpeed * 0.5

            if (!downloading) {
                lowSamples = 0
                if (smoothedSpeed >= net.threshold) {
                    highSamples++
                    if (highSamples >= 3) {
                        downloading = true
                    }
                } else {
                    highSamples = 0
                }
            } else {
                highSamples = 0
                if (smoothedSpeed < net.threshold / 2) {
                    lowSamples++
                    if (lowSamples >= 3) {
                        downloading = false
                    }
                } else {
                    lowSamples = 0
                }
            }
        })
    }

    function updateTimer() {
        var canRun = net.enabled && typeof net.run === "function"
        pollTimer.running = canRun
        if (!net.enabled) {
            reset()
        }
    }

    onEnabledChanged: updateTimer()
    onRunChanged: updateTimer()

    Timer {
        id: pollTimer
        interval: 2000
        repeat: true
        onTriggered: net.poll()
    }

    Component.onCompleted: updateTimer()
}
