import QtQuick 2.15

Item {
    id: checks
    visible: false

    property var run: null
    property bool enabled: true
    property var known: ({})
    property var emitted: ({})
    property var failing: []
    readonly property int failingCount: failing.length
    // Failing pull requests you chose to ignore, "owner/name#12@<commit>" separated by spaces.
    // A new commit on the pull request brings it back.
    property string ignored: ""

    signal checkFinished(string repo, int number, string title, string url, bool passed)
    signal ignoredPruned(string ignored)   // closed or updated pull requests were dropped from the list

    function isIgnored(key, oid) {
        return (" " + checks.ignored + " ").indexOf(" " + key + "@" + oid + " ") >= 0
    }

    // The new `ignored` list with this pull request's current commit added; it leaves `failing` at once.
    function ignoring(repo, number) {
        var key = repo + "#" + number
        var entry = checks.known[key]
        checks.failing = checks.failing.filter(function(pr) { return pr.repo + "#" + pr.number !== key })
        var kept = checks.ignored.split(" ").filter(function(item) { return item && item.split("@")[0] !== key })
        if (entry && entry.oid) {
            kept.push(key + "@" + entry.oid)
        }
        return kept.join(" ")
    }

    function updateTimers() {
        var canRun = checks.enabled && typeof checks.run === "function"
        pollTimer.running = canRun
        startupTimer.running = canRun
        if (!checks.enabled) {
            // Turned off: the failing pull requests leave the island at once.
            checks.known = {}
            checks.failing = []
        }
    }

    function pollCommand() {
        var query = "query { viewer { pullRequests(states: OPEN, first: 30, orderBy: {field: UPDATED_AT, direction: DESC}) { nodes { number title url repository { nameWithOwner } commits(last: 1) { nodes { commit { oid statusCheckRollup { state } } } } } } } }"
        return "gh api graphql -f query='" + query + "'"
    }

    function refresh() {
        if (!checks.enabled || typeof checks.run !== "function") {
            return
        }

        checks.run(pollCommand(), function(stdout) {
            if (!checks.enabled) {
                return   // turned off while gh was answering
            }
            var result
            try {
                result = JSON.parse(stdout || "")
            } catch (error) {
                return
            }

            if (!result || !result.data || !result.data.viewer || !result.data.viewer.pullRequests) {
                return
            }

            var nodes = result.data.viewer.pullRequests.nodes
            if (!nodes || !nodes.length) {
                checks.known = {}
                checks.failing = []
                return
            }

            var nextKnown = {}
            var nextFailing = []
            for (var i = 0; i < nodes.length; i++) {
                var pr = nodes[i]
                if (!pr || !pr.repository || typeof pr.number !== "number") {
                    continue
                }

                var commitNodes = pr.commits && pr.commits.nodes
                var commit = commitNodes && commitNodes.length ? commitNodes[0].commit : null
                var oid = commit && commit.oid ? String(commit.oid) : ""
                var state = commit && commit.statusCheckRollup ? commit.statusCheckRollup.state : null
                var repo = String(pr.repository.nameWithOwner || "")
                var key = repo + "#" + pr.number
                var previous = checks.known[key]
                var finished = state === "SUCCESS" || state === "FAILURE" || state === "ERROR"
                var passed = state === "SUCCESS"

                var eventKey = key + "|" + oid + "|" + state
                var transitioned = previous && oid && finished &&
                                   ((previous.oid !== oid) ||
                                    (oid === previous.oid &&
                                     (previous.state === "PENDING" || previous.state === "EXPECTED")))
                if (transitioned && !checks.emitted[eventKey]) {
                    // Keep event keys so an unusual state regression cannot duplicate a notification.
                    checks.emitted[eventKey] = true
                    checks.checkFinished(repo, pr.number, String(pr.title || ""), String(pr.url || ""), passed)
                }

                nextKnown[key] = { oid: oid, state: state }
                if ((state === "FAILURE" || state === "ERROR") && !checks.isIgnored(key, oid)) {
                    nextFailing.push({
                        repo: repo,
                        number: pr.number,
                        title: String(pr.title || ""),
                        url: String(pr.url || "")
                    })
                }
            }

            checks.known = nextKnown
            checks.failing = nextFailing
            var stillIgnored = checks.ignored.split(" ").filter(function(item) {
                var at = item.lastIndexOf("@")
                return at > 0 && nextKnown[item.slice(0, at)] && nextKnown[item.slice(0, at)].oid === item.slice(at + 1)
            }).join(" ")
            if (stillIgnored !== checks.ignored) {
                checks.ignoredPruned(stillIgnored)
            }
        })
    }

    onEnabledChanged: updateTimers()
    onRunChanged: updateTimers()

    Timer {
        id: pollTimer
        interval: 180000
        repeat: true
        onTriggered: checks.refresh()
    }

    Timer {
        id: startupTimer
        interval: 20000
        repeat: false
        onTriggered: checks.refresh()
    }

    Component.onCompleted: checks.updateTimers()
}
