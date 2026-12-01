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
    // The program receiving the most right now ("Chrome"), or "" when it can't be told: ss only
    // counts your own programs' TCP connections, so QUIC (UDP) and system services don't show.
    property string topApp: ""
    property var socketBytes: null   // bytes received per connection at the last look

    // ss shows the command name, cut to 15 characters; a few get their usual names.
    function appName(command) {
        var known = {
            "chrome": "Chrome", "chromium": "Chromium", "firefox": "Firefox", "firefox-bin": "Firefox",
            "steam": "Steam", "steamwebhelper": "Steam", "plasma-discover": "Discover", "code": "VS Code",
            "telegram-deskto": "Telegram", "qbittorrent": "qBittorrent", "transmission-gt": "Transmission",
            "brave": "Brave", "opera": "Opera", "vivaldi-bin": "Vivaldi", "thunderbird": "Thunderbird"
        }
        if (known.hasOwnProperty(command)) {
            return known[command]
        }
        return command.charAt(0).toUpperCase() + command.slice(1)
    }

    // Which program received the most since the last look, from `ss -tinpH`.
    function updateTopApp() {
        net.run("ss -tinpH", function(stdout) {
            var lines = String(stdout || "").split("\n")
            var now = {}
            var perApp = {}
            var key = "", app = ""
            for (var i = 0; i < lines.length; i++) {
                var line = lines[i]
                if (!/^\s/.test(line)) {
                    // A connection: "ESTAB 0 0 local peer users:(("chrome",pid=1,fd=2))"
                    var fields = line.trim().split(/\s+/)
                    var user = /users:\(\("([^"]+)"/.exec(line)
                    key = fields.length >= 5 ? fields[3] + " " + fields[4] : ""
                    app = user ? user[1] : ""
                    continue
                }
                var received = /bytes_received:(\d+)/.exec(line)
                if (!received || !key || !app) {
                    continue
                }
                var bytes = Number(received[1])
                now[key] = bytes
                if (net.socketBytes) {
                    // A connection that is new since the last look received all of it in between.
                    var delta = bytes - (net.socketBytes.hasOwnProperty(key) ? net.socketBytes[key] : 0)
                    if (delta > 0) {
                        perApp[app] = (perApp[app] || 0) + delta
                    }
                }
            }
            var first = !net.socketBytes
            net.socketBytes = now
            if (first || !net.downloading && net.highSamples === 0) {
                return
            }
            var best = "", bestBytes = 0, total = 0
            for (var name in perApp) {
                total += perApp[name]
                if (perApp[name] > bestBytes) {
                    best = name
                    bestBytes = perApp[name]
                }
            }
            // Name it only when it takes most of what ss can see, and a real share of the speed.
            net.topApp = best && bestBytes >= total / 2 && bestBytes >= net.threshold / 4 ? appName(best) : ""
        })
    }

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
        topApp = ""
        socketBytes = null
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

            // Look for the program only while a big download is starting or running.
            if (downloading || highSamples > 0) {
                updateTopApp()
            } else if (socketBytes) {
                topApp = ""
                socketBytes = null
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
