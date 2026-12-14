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
        anchors.leftMargin: panel.win.sc(22)
        anchors.rightMargin: panel.win.sc(22)
        anchors.topMargin: panel.win.sc(16)
        anchors.bottomMargin: panel.win.sc(14)
        spacing: panel.win.sc(8)

        RowLayout {
            Layout.fillWidth: true
            spacing: panel.win.sc(8)
            Kirigami.Icon {
                Layout.preferredWidth: panel.win.sc(18)
                Layout.preferredHeight: panel.win.sc(18)
                source: panel.island.claudeIcon
            }
            PC3.Label {
                text: "Claude"
                color: "white"
                font.pixelSize: panel.win.fs(15)
                font.weight: Font.DemiBold
            }
            PC3.Label {
                Layout.fillWidth: true
                text: panel.folderName
                color: panel.win.subtleColor
                font.pixelSize: panel.win.fs(12)
                elide: Text.ElideMiddle
            }
            PC3.Label {
                text: panel.island.claudeUsageText
                color: panel.win.subtleColor
                font.pixelSize: panel.win.fs(11)
            }
        }

        // The question.
        PC3.Label {
            Layout.fillWidth: true
            text: panel.ask.prompt || ""
            color: panel.win.subtleColor
            font.pixelSize: panel.win.fs(12)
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
                font.pixelSize: panel.win.fs(13)
                lineHeight: 1.15
            }
            // Fades the bottom edge when there is more below.
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: panel.win.sc(18)
                visible: panel.scroll < panel.maxScroll - 2
                gradient: Gradient {
                    GradientStop { position: 0; color: "#00000000" }
                    GradientStop { position: 1; color: panel.win.pillBgColor }
                }
            }
        }

        // Claude wants to edit a file or run a command: nothing happens until you answer.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(panel.win.sc(70), panel.win.fs(13) * 2 + panel.win.sc(40))
            visible: !!panel.approval
            radius: panel.win.sc(16)
            color: Qt.rgba(1, 0.62, 0.04, 0.14)
            border.width: 1
            border.color: Qt.rgba(1, 0.62, 0.04, 0.35)
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: panel.win.sc(10)
                anchors.leftMargin: panel.win.sc(14)
                spacing: panel.win.sc(4)
                RowLayout {
                    Layout.fillWidth: true
                    PC3.Label {
                        Layout.fillWidth: true
                        text: panel.approval ? panel.island.tr("Claude wants to: %1", panel.approval.what) : ""
                        color: "#ffb340"
                        font.pixelSize: panel.win.fs(13)
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Chip {
                        text: panel.island.tr("Deny")
                        textColor: "#ff6961"
                        fontScale: panel.win.fontScale
                        pillScale: panel.win.pillScale
                        onClicked: panel.island.claude.answer(panel.approval.id, false)
                    }
                    Chip {
                        text: panel.island.tr("Allow")
                        textColor: "#30d158"
                        fontScale: panel.win.fontScale
                        pillScale: panel.win.pillScale
                        onClicked: panel.island.claude.answer(panel.approval.id, true)
                    }
                    // Allows this and everything else Claude asks for in this task.
                    Chip {
                        text: panel.island.tr("Allow all")
                        textColor: "#30d158"
                        fontScale: panel.win.fontScale
                        pillScale: panel.win.pillScale
                        onClicked: panel.island.claude.answer(panel.approval.id, "all")
                    }
                }
                PC3.Label {
                    Layout.fillWidth: true
                    text: panel.approval ? panel.approval.detail : ""
                    color: panel.win.subtleColor
                    font.pixelSize: panel.win.fs(11)
                    font.family: "monospace"
                    elide: Text.ElideMiddle
                    visible: text.length > 0
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: panel.win.sc(6)
            // What Claude is doing right now.
            PC3.Label {
                Layout.fillWidth: true
                text: panel.busy ? (panel.ask.step || panel.island.tr("Thinking")) + "…"
                    : panel.ask.state === "stopped" ? panel.island.tr("Stopped") : ""
                color: panel.island.claudeColor
                font.pixelSize: panel.win.fs(12)
                elide: Text.ElideRight
            }
            Chip {
                visible: panel.busy
                text: panel.island.tr("Stop")
                textColor: "#ff6961"
                fontScale: panel.win.fontScale
                pillScale: panel.win.pillScale
                onClicked: panel.island.claude.stopAsk()
            }
            Chip {
                visible: !panel.busy && !!panel.ask.session
                text: panel.island.tr("Follow up")
                fontScale: panel.win.fontScale
                pillScale: panel.win.pillScale
                onClicked: panel.island.claudeOpenAsk(true)
            }
            Chip {
                visible: !!panel.ask.session
                text: panel.island.tr("Terminal")
                fontScale: panel.win.fontScale
                pillScale: panel.win.pillScale
                onClicked: panel.island.claudeOpenTerminal()
            }
            Chip {
                text: panel.island.tr("Close")
                fontScale: panel.win.fontScale
                pillScale: panel.win.pillScale
                onClicked: panel.island.claudePanel = false
            }
        }
    }
}
