// --selftest: walks the island through its faces so every shim, icon and binding gets used once,
// and saves a screenshot of each (shots/<name>.png in the app's data folder; CI uploads them).
// main.cpp fails the run on any warning printed meanwhile.
import QtQuick

Item {
    id: test
    property var island
    property var settingsWindow
    property var camera
    property var battery
    property int step: 0

    // [name, what to do]; each face is photographed just before the next step starts.
    readonly property var steps: [
        ["idle", () => {}],
        ["notification", () => island.pushToast({ icon: "preferences-desktop-notification", caption: "Self-test",
                                                  title: "A notification", body: "with a body", accent: "" })],
        ["volume", () => { island.dismissToast(); island.showOsd("audio-volume-high", 60); }],
        ["timer", () => island.startTimer(25)],
        ["open", () => { island.expanded = true; }],
        ["focus", () => { island.expanded = false; island.cancelTimer(); island.startFocus(); }],
        ["battery_unplugged", () => { island.stopFocus(); test.battery.fake(35, false); }],
        ["battery_low", () => test.battery.fake(9, false)],
        ["charging", () => test.battery.fake(9, true)],
        ["adhkar", () => { island.dismissToast(); island.openAdhkar("morning"); }],
        ["claude_panel", () => { island.closeAdhkar(); island.claudePanel = true; island.expanded = true; }],
        ["arabic_open", () => { island.claudePanel = false; island.cfg.language = "ar"; }],
        ["arabic_idle", () => { island.expanded = false; }],
        ["settings", () => { island.cfg.language = "auto"; settingsWindow.open(); }],
        ["end", () => settingsWindow.close()],
    ]

    Timer {
        interval: 1500
        repeat: true
        running: test.step < test.steps.length
        onTriggered: {
            if (test.step > 0) {
                test.camera.screenshot(test.steps[test.step - 1][0]);
            }
            console.info("selftest step " + test.steps[test.step][0]);
            test.steps[test.step][1]();
            test.step++;
        }
    }
}
