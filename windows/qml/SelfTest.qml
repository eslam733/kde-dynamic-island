// --selftest: walks the island through its faces so every shim, icon and binding gets used once.
// main.cpp fails the run on any warning printed meanwhile.
import QtQuick

Item {
    id: test
    property var island
    property var settingsWindow
    property int step: 0

    readonly property var steps: [
        () => island.pushToast({ icon: "preferences-desktop-notification", caption: "Self-test",
                                 title: "A notification", body: "with a body", accent: "" }),
        () => island.showOsd("audio-volume-high", 60),
        () => { island.dismissToast(); island.startTimer(1); },
        () => { island.expanded = true; },
        () => { island.expanded = false; island.cancelTimer(); island.startFocus(); },
        () => { island.stopFocus(); island.openAdhkar("morning"); },
        () => { island.closeAdhkar(); island.claudePanel = true; island.expanded = true; },
        () => { island.claudePanel = false; island.expanded = false; settingsWindow.open(); },
        () => { settingsWindow.close(); island.cfg.language = "ar"; island.expanded = true; },
        () => { island.expanded = false; island.cfg.language = "auto"; },
    ]

    Timer {
        interval: 800
        repeat: true
        running: test.step < test.steps.length
        onTriggered: {
            console.info("selftest step " + test.step);
            test.steps[test.step]();
            test.step++;
        }
    }
}
