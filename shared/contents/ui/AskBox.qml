// The "Ask Claude" box that opens under the island: type what you want, Enter sends it,
// Esc closes. Each build's IslandWindows puts it in a window that can take the keyboard.
import QtQuick 2.15
import QtQuick.Layouts 1.15
import org.kde.plasma.components 3.0 as PC3
import org.kde.kirigami 2.20 as Kirigami

Rectangle {
    id: box
    property var island

    width: 440
    height: 98
    radius: 26
    color: "#000000"
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.12)
    Kirigami.Theme.colorSet: Kirigami.Theme.Complementary
    Kirigami.Theme.inherit: false

    // Called each time the box opens.
    function reset() {
        prompt.text = "";
        const ask = island.claude.ask;
        folder.text = island.claudeFollowUp && ask ? ask.folder : (island.cfg.claudeFolder || "~");
        prompt.forceActiveFocus();
    }
    function send() {
        island.claudeSend(prompt.text, folder.text);
    }
    function close() {
        island.claudeAskOpen = false;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 14
        anchors.topMargin: 12
        anchors.bottomMargin: 10
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Kirigami.Icon {
                Layout.preferredWidth: 20
                Layout.preferredHeight: 20
                source: box.island.claudeIcon
            }
            PC3.TextField {
                id: prompt
                Layout.fillWidth: true
                placeholderText: box.island.claudeFollowUp ? box.island.tr("Follow up…")
                    : box.island.tr("Ask Claude to do something…")
                font.pixelSize: 14
                color: "white"
                placeholderTextColor: "#8e8e93"
                leftPadding: 12
                rightPadding: 12
                background: Rectangle {
                    implicitHeight: 34
                    radius: 12
                    color: "#1c1c1e"
                    border.width: 1
                    border.color: prompt.activeFocus ? "#e0896a" : Qt.rgba(1, 1, 1, 0.08)
                }
                onAccepted: box.send()
                Keys.onEscapePressed: box.close()
            }
            PC3.ToolButton {
                icon.name: "document-send"
                enabled: prompt.text.trim().length > 0
                onClicked: box.send()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            PC3.Label {
                text: box.island.tr("Folder")
                color: "#a1a1a6"
                font.pixelSize: 11
            }
            PC3.TextField {
                id: folder
                Layout.fillWidth: true
                // A follow-up stays in the folder of the conversation.
                enabled: !box.island.claudeFollowUp
                font.pixelSize: 11
                color: enabled ? "white" : "#8e8e93"
                leftPadding: 9
                rightPadding: 9
                background: Rectangle {
                    implicitHeight: 24
                    radius: 9
                    color: "#1c1c1e"
                    border.width: 1
                    border.color: folder.activeFocus ? "#e0896a" : Qt.rgba(1, 1, 1, 0.08)
                }
                onAccepted: box.send()
                Keys.onEscapePressed: box.close()
            }
            PC3.Label {
                text: box.island.tr("Enter to send · Esc to close")
                color: "#6e6e73"
                font.pixelSize: 10
            }
        }
    }
}
