import QtQuick 2.15

Item {
    id: bridge
    visible: false

    // Inputs
    property var run: null
    property bool enabled: false
    property string scriptPath: ""

    // Outputs
    property var sessions: []
    property var activeSessions: []
    property int workingCount: 0
    property var waitingSession: null
    property var usage: null
    property var ask: null
    property bool askBusy: false
    property var approvals: []
    property bool available: false
    property real now: 0

    // Internal state for change tracking
    property var previousSessions: ({})
    property var previousApprovals: ({})
    property var previousAsk: null
    property bool firstPoll: true

    // Signals
    signal sessionNeedsApproval(var session)
    signal sessionFinished(var session)
    signal sessionFailed(var session)
    signal approvalRequested(var approval)
    signal askFinished(var ask)

    function quote(s) {
        return "'" + String(s || "").replace(/'/g, "'\\''") + "'"
    }

    function reset() {
        bridge.sessions = []
        bridge.activeSessions = []
        bridge.workingCount = 0
        bridge.waitingSession = null
        bridge.usage = null
        bridge.ask = null
        bridge.askBusy = false
        bridge.approvals = []
        bridge.available = false
        bridge.now = 0

        bridge.previousSessions = {}
        bridge.previousApprovals = {}
        bridge.previousAsk = null
        bridge.firstPoll = true
    }

    function updateTimer() {
        var canRun = bridge.enabled && typeof bridge.run === "function" && bridge.scriptPath !== ""
        if (canRun) {
            var busy = bridge.activeSessions.length > 0 || bridge.askBusy || bridge.approvals.length > 0
            pollTimer.interval = busy ? 1000 : 5000
            pollTimer.running = true
        } else {
            pollTimer.running = false
            if (!bridge.enabled) {
                reset()
            }
        }
    }

    function refresh() {
        if (!bridge.enabled || typeof bridge.run !== "function" || !bridge.scriptPath) {
            return
        }

        var cmd = "python3 " + quote(bridge.scriptPath) + " status"
        bridge.run(cmd, function(stdout) {
            var result
            try {
                result = JSON.parse(stdout || "")
            } catch (error) {
                return
            }
            if (!result) {
                return
            }

            var nextSessions = result.sessions || []
            var nextApprovals = result.approvals || []
            var nextAsk = result.ask || null

            var nextActive = []
            var nextWaiting = null
            var nextWorkingCount = 0

            var currentSessions = {}
            var currentApprovals = {}

            for (var i = 0; i < nextSessions.length; i++) {
                var s = nextSessions[i]
                if (!s || !s.id) {
                    continue
                }
                currentSessions[s.id] = s

                if (s.state === "working" || s.state === "waiting") {
                    nextActive.push(s)
                    if (s.state === "working") {
                        nextWorkingCount++
                    }
                    if (s.state === "waiting" && !nextWaiting) {
                        nextWaiting = s
                    }
                }

                if (!bridge.firstPoll) {
                    var prevS = bridge.previousSessions[s.id]
                    var prevState = prevS ? prevS.state : ""
                    if (prevState !== s.state) {
                        if (s.state === "waiting") {
                            bridge.sessionNeedsApproval(s)
                        } else if (s.state === "done") {
                            if (result.now - (s.finished || 0) <= 120) {
                                bridge.sessionFinished(s)
                            }
                        } else if (s.state === "error") {
                            bridge.sessionFailed(s)
                        }
                    }
                }
            }

            nextActive.sort(function(a, b) {
                var ta = a.updated || a.started || 0
                var tb = b.updated || b.started || 0
                return tb - ta
            })

            for (var j = 0; j < nextApprovals.length; j++) {
                var a = nextApprovals[j]
                if (!a || !a.id) {
                    continue
                }
                currentApprovals[a.id] = a

                if (!bridge.firstPoll && !bridge.previousApprovals[a.id]) {
                    bridge.approvalRequested(a)
                }
            }

            var nextAskBusy = nextAsk ? (nextAsk.state === "starting" || nextAsk.state === "working") : false

            // An ask that ended since the last poll; a quick one may never have been seen busy.
            if (!bridge.firstPoll && nextAsk) {
                var sameAsk = !!bridge.previousAsk && nextAsk.id === bridge.previousAsk.id
                var prevAskBusy = sameAsk && (bridge.previousAsk.state === "starting" || bridge.previousAsk.state === "working")
                var currAskDone = nextAsk.state === "done" || nextAsk.state === "error" || nextAsk.state === "stopped"
                if (currAskDone && (prevAskBusy || !sameAsk)) {
                    bridge.askFinished(nextAsk)
                }
            }

            bridge.sessions = nextSessions
            bridge.activeSessions = nextActive
            bridge.workingCount = nextWorkingCount
            bridge.waitingSession = nextWaiting
            bridge.usage = result.usage || null
            bridge.ask = nextAsk
            bridge.askBusy = nextAskBusy
            bridge.approvals = nextApprovals
            bridge.available = !!result.claude
            bridge.now = result.now || 0

            bridge.previousSessions = currentSessions
            bridge.previousApprovals = currentApprovals
            bridge.previousAsk = nextAsk
            bridge.firstPoll = false

            bridge.updateTimer()
        })
    }

    function askClaude(folder, prompt, followUp) {
        var cmd = "python3 " + quote(bridge.scriptPath) + " ask "
        if (followUp) {
            cmd += "--resume "
        }
        cmd += quote(folder) + " " + quote(prompt)
        if (typeof bridge.run === "function") {
            bridge.run(cmd, function() {
                refreshTimer.start()
            })
        }
    }

    function stopAsk() {
        var cmd = "python3 " + quote(bridge.scriptPath) + " stop"
        if (typeof bridge.run === "function") {
            bridge.run(cmd, function() {
                refreshTimer.start()
            })
        }
    }

    // decision: true/"allow", false/"deny", or "app" (hand a session's question back to Claude Code).
    function answer(id, decision) {
        var d = decision === true ? "allow" : decision === false ? "deny" : String(decision)
        var cmd = "python3 " + quote(bridge.scriptPath) + " answer " + quote(id) + " " + quote(d)
        if (typeof bridge.run === "function") {
            bridge.run(cmd, function() {
                refreshTimer.start()
            })
        }
    }

    // approvals: also answer every session's permission questions in the island, waiting `wait` seconds.
    function install(approvals, wait) {
        var cmd = "python3 " + quote(bridge.scriptPath) + " install"
            + (approvals ? " --approvals " + Math.max(5, Math.min(120, parseInt(wait) || 25)) : "")
        if (typeof bridge.run === "function") {
            bridge.run(cmd, function() {
                refreshTimer.start()
            })
        }
    }

    function uninstall() {
        var cmd = "python3 " + quote(bridge.scriptPath) + " uninstall"
        if (typeof bridge.run === "function") {
            bridge.run(cmd, function() {
                refreshTimer.start()
            })
        }
    }

    // Calls back with the path of a local clone of owner/name, or "" when there is none.
    function findRepo(repo, callback) {
        if (typeof bridge.run !== "function") {
            callback("")
            return
        }
        bridge.run("python3 " + quote(bridge.scriptPath) + " find-repo " + quote(repo), function(stdout) {
            callback(String(stdout || "").trim())
        })
    }

    // Brings the window a session runs in (terminal or desktop app) to the front.
    function focus(sessionId) {
        if (typeof bridge.run === "function") {
            bridge.run("python3 " + quote(bridge.scriptPath) + " focus " + quote(sessionId), null)
        }
    }

    onEnabledChanged: {
        updateTimer()
        if (enabled) {
            refresh()
        }
    }
    onRunChanged: updateTimer()
    onScriptPathChanged: updateTimer()

    Timer {
        id: pollTimer
        interval: 5000
        repeat: true
        onTriggered: bridge.refresh()
    }

    Timer {
        id: refreshTimer
        interval: 300
        repeat: false
        onTriggered: bridge.refresh()
    }

    Component.onCompleted: updateTimer()
}
