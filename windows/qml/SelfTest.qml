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
    property var player
    property int step: 0
    // main.cpp exits on this; a run that never gets here fails.
    signal finished()

    // Starts each face from a quiet island: no queued messages, nothing open.
    function quiet() {
        island.toastQueue = [];
        island.dismissToast();
        island.expanded = false;
        island.hovering = false;
    }

    // [name, what to do]; each face is photographed just before the next step starts.
    readonly property var steps: [
        ["idle", () => {}],
        ["notification", () => island.pushToast({ icon: "preferences-desktop-notification", caption: "Self-test",
                                                  title: "A notification", body: "with a body", accent: "" })],
        ["volume", () => { quiet(); island.showOsd("audio-volume-high", 60); }],
        ["timer", () => island.startTimer(25)],
        ["open", () => { island.hovering = true; island.expanded = true; }],
        ["focus", () => { quiet(); island.cancelTimer(); island.startFocus(); }],
        ["music", () => { island.stopFocus(); test.player.fake("Self-test song", "An artist", true); }],
        ["music_open", () => { island.hovering = true; island.expanded = true; }],
        ["music_paused", () => { quiet(); test.player.fake("Self-test song", "An artist", false); }],
        ["layout_chip", () => { test.player.fake("", "", false); island.showChip("input-keyboard", "English (US)"); }],
        ["caps_lock", () => island.showChip("input-caps-on", island.tr("Caps Lock on"))],
        ["bluetooth", () => island.src.bluetoothChanged("Headphones", "audio-headphones", true, 80)],
        ["toast_with_button", () => { quiet(); island.pushToast({ icon: "chronometer", caption: "Self-test",
                                                                    title: "A reminder", body: "with a button", accent: "",
                                                                    actions: [{ name: "local:water", label: "Drank one" }] }); }],
        ["battery_unplugged", () => { quiet(); test.battery.fake(35, false); }],
        ["battery_low", () => { quiet(); test.battery.fake(9, false); }],
        ["charging", () => { quiet(); test.battery.fake(9, true); }],
        ["adhkar", () => { quiet(); island.hovering = true; island.openAdhkar("morning"); }],
        ["claude_panel", () => { island.closeAdhkar(); quiet(); island.hovering = true;
                                 island.claudePanel = true; island.expanded = true; }],
        ["arabic_open", () => { island.claudePanel = false; island.cfg.language = "ar"; }],
        ["arabic_idle", () => quiet()],
        ["settings", () => { island.cfg.language = "auto"; settingsWindow.open(); }],
        ["end", () => { settingsWindow.close(); test.finished(); }],
    ]

    Timer {
        interval: 1500
        repeat: true
        running: test.island.ready && test.step < test.steps.length
        onTriggered: {
            if (test.step > 0) {
                test.camera.screenshot(test.steps[test.step - 1][0]);
                console.info("selftest shot " + test.steps[test.step - 1][0] + ": mode " + island.mode
                             + ", full-screen quiet " + island.fullScreenQuiet);
            }
            console.info("selftest step " + test.steps[test.step][0]);
            test.steps[test.step][1]();
            test.step++;
        }
    }
}
