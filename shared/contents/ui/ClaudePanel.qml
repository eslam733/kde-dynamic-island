// The open island's Claude page: the question asked from the island, Claude's answer as it
// arrives, Allow / Deny for each file edit or command, and what to do next.
// Its buttons are found by IslandView's hit-testing like every other button.
import QtQuick 2.15
import QtQuick.Layouts 1.15
import org.kde.plasma.components 3.0 as PC3
import org.kde.kirigami 2.20 as Kirigami

Layer {
    id: panel
    property var win
    readonly property var island: win.island
    readonly property var ask: island.claude.ask || ({})
    // Only the island's own question; other sessions' questions show in the Claude row and messages.
    readonly property var approval: island.claudeAskApprovals.length ? island.claudeAskApprovals[0] : null
    readonly property bool busy: island.claude.askBusy
    readonly property string folderName: String(ask.folder || "").replace(/\/+$/, "").split("/").pop() || "~"

    // Scrolling the answer with the mouse wheel (IslandMouseArea calls this).
    property real scroll: 0
    readonly property real maxScroll: Math.max(0, answer.implicitHeight - answerBox.height)
    function scrollBy(pixels) {
        scroll = Math.max(0, Math.min(maxScroll, scroll + pixels));
        followEnd = scroll >= maxScroll - 2;
    }
    // While the answer streams in, keep its newest lines in view unless you scrolled up.
    property bool followEnd: true
    onMaxScrollChanged: if (followEnd && busy) scroll = maxScroll
    Connections {
        target: panel.island.claude
        function onAskChanged() {
            if (panel.ask.id !== panel.shownId) {
                panel.shownId = panel.ask.id || "";
                panel.scroll = 0;
                panel.followEnd = true;
            }
        }
    }
    property string shownId: ""

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 22
        anchors.rightMargin: 22
        anchors.topMargin: 16
        anchors.bottomMargin: 14
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Kirigami.Icon {
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18
                source: panel.island.claudeIcon
            }
            PC3.Label {
                text: "Claude"
                color: "white"
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }
            PC3.Label {
                Layout.fillWidth: true
                text: panel.folderName
                color: panel.win.subtleColor
                font.pixelSize: 12
                elide: Text.ElideMiddle
            }
            PC3.Label {
                text: panel.island.claudeUsageText
                color: panel.win.subtleColor
                font.pixelSize: 11
            }
        }

        // The question.
        PC3.Label {
            Layout.fillWidth: true
            text: panel.ask.prompt || ""
            color: panel.win.subtleColor
            font.pixelSize: 12
            elide: Text.ElideRight
            maximumLineCount: 1
        }

        // The answer, plain text so nothing in it can load or run.
        Item {
            id: answerBox
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            Text {
                id: answer
                width: parent.width
                y: -panel.scroll
                text: panel.ask.text || (panel.busy ? "" : (panel.ask.message || ""))
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: panel.ask.state === "error" ? "#ff6961" : "white"
                font.pixelSize: 13
                lineHeight: 1.15
            }
            // Fades the bottom edge when there is more below.
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 18
                visible: panel.scroll < panel.maxScroll - 2
                gradient: Gradient {
                    GradientStop { position: 0; color: "#00000000" }
                    GradientStop { position: 1; color: "#000000" }
                }
            }
        }

        // Claude wants to edit a file or run a command: nothing happens until you answer.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 70
            visible: !!panel.approval
            radius: 16
            color: Qt.rgba(1, 0.62, 0.04, 0.14)
            border.width: 1
            border.color: Qt.rgba(1, 0.62, 0.04, 0.35)
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                anchors.leftMargin: 14
                spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    PC3.Label {
                        Layout.fillWidth: true
                        text: panel.approval ? panel.island.tr("Claude wants to: %1", panel.approval.what) : ""
                        color: "#ffb340"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Chip {
                        text: panel.island.tr("Deny")
                        textColor: "#ff6961"
                        onClicked: panel.island.claude.answer(panel.approval.id, false)
                    }
                    Chip {
                        text: panel.island.tr("Allow")
                        textColor: "#30d158"
                        onClicked: panel.island.claude.answer(panel.approval.id, true)
                    }
                    // Allows this and everything else Claude asks for in this task.
                    Chip {
                        text: panel.island.tr("Allow all")
                        textColor: "#30d158"
                        onClicked: panel.island.claude.answer(panel.approval.id, "all")
                    }
                }
                PC3.Label {
                    Layout.fillWidth: true
                    text: panel.approval ? panel.approval.detail : ""
                    color: panel.win.subtleColor
                    font.pixelSize: 11
                    font.family: "monospace"
                    elide: Text.ElideMiddle
                    visible: text.length > 0
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            // What Claude is doing right now.
            PC3.Label {
                Layout.fillWidth: true
                text: panel.busy ? (panel.ask.step || panel.island.tr("Thinking")) + "…"
                    : panel.ask.state === "stopped" ? panel.island.tr("Stopped") : ""
                color: panel.island.claudeColor
                font.pixelSize: 12
                elide: Text.ElideRight
            }
            Chip {
                visible: panel.busy
                text: panel.island.tr("Stop")
                textColor: "#ff6961"
                onClicked: panel.island.claude.stopAsk()
            }
            Chip {
                visible: !panel.busy && !!panel.ask.session
                text: panel.island.tr("Follow up")
                onClicked: panel.island.claudeOpenAsk(true)
            }
            Chip {
                visible: !!panel.ask.session
                text: panel.island.tr("Terminal")
                onClicked: panel.island.claudeOpenTerminal()
            }
            // Fixing a pull request's failing checks: stop, and leave that failure alone.
            Chip {
                visible: !!panel.island.claudeAskPr
                text: panel.island.tr("Ignore")
                onClicked: panel.island.claudeIgnorePr(panel.island.claudeAskPr.repo, panel.island.claudeAskPr.number)
            }
            Chip {
                text: panel.island.tr("Close")
                onClicked: panel.island.claudePanel = false
            }
        }
    }
}
