// The open island's adhkar counter: one dhikr at a time, tap anywhere on the page to count,
// Skip and Close. Long adhkar get a smaller font and scroll with the mouse wheel.
// Its buttons are found by IslandView's hit-testing like every other button; a click elsewhere
// on the page is a tap (the page itself is tappable).
import QtQuick 2.15
import QtQuick.Layouts 1.15
import org.kde.plasma.components 3.0 as PC3
import "adhkarRules.js" as AdhkarRules

Layer {
    id: panel
    property var win
    readonly property var island: win.island
    readonly property var cur: island.adhkarState
    readonly property var item: cur ? cur.set[cur.index] : null
    readonly property string kind: cur ? cur.kind : ""
    readonly property color accent: kind === "evening" ? "#bf5af2" : kind === "morning" ? "#ffd60a" : "#30d158"

    // A click on the page counts one.
    readonly property bool tappable: true
    function tap(x, y) { island.adhkarTap(); }

    // Scrolling a long dhikr (IslandMouseArea calls this through IslandView).
    property real scroll: 0
    readonly property real maxScroll: Math.max(0, dhikrText.implicitHeight - textBox.height)
    function scrollBy(pixels) {
        scroll = Math.max(0, Math.min(maxScroll, scroll + pixels));
    }
    onItemChanged: scroll = 0

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: panel.win.sc(22)
        anchors.rightMargin: panel.win.sc(22)
        anchors.topMargin: panel.win.sc(16)
        anchors.bottomMargin: panel.win.sc(14)
        spacing: panel.win.sc(10)
        visible: !panel.island.adhkarDone

        RowLayout {
            Layout.fillWidth: true
            spacing: panel.win.sc(8)
            Rectangle { width: panel.win.sc(6); height: panel.win.sc(6); radius: width / 2; color: panel.accent }
            PC3.Label {
                Layout.fillWidth: true
                text: panel.kind === "morning" ? panel.island.tr("Morning adhkar")
                    : panel.kind === "evening" ? panel.island.tr("Evening adhkar")
                    : panel.kind === "tasbeeh" ? panel.island.tr("Tasbeeh") : panel.island.tr("Dhikr")
                color: panel.accent
                font.pixelSize: panel.win.fs(12)
            }
            PC3.Label {
                visible: !!panel.cur && panel.cur.set.length > 1
                text: panel.cur ? panel.island.tr("%1 of %2", panel.cur.index + 1, panel.cur.set.length) : ""
                color: "#8e8e93"
                font.pixelSize: panel.win.fs(12)
            }
        }

        // The dhikr, right to left, scrolled when it's longer than the box.
        Item {
            id: textBox
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            PC3.Label {
                id: dhikrText
                width: parent.width
                y: panel.maxScroll > 0 ? -panel.scroll : Math.max(0, (textBox.height - implicitHeight) / 2)
                text: panel.item ? panel.item.text : ""
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                color: "white"
                font.pixelSize: AdhkarRules.fontSizeFor(text.length, panel.win.fs(21))
                lineHeight: 1.15
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: panel.win.sc(12)

            // The count: a ring that fills up, with "7 / 33" inside.
            Item {
                Layout.preferredWidth: panel.win.sc(58)
                Layout.preferredHeight: panel.win.sc(58)
                ProgressRing {
                    anchors.fill: parent
                    color: panel.accent
                    value: panel.item ? panel.cur.count / panel.item.count : 0
                }
                PC3.Label {
                    anchors.centerIn: parent
                    text: panel.item ? panel.cur.count + "/" + panel.item.count : ""
                    color: "white"
                    font.pixelSize: panel.item && panel.item.count >= 100 ? panel.win.fs(12) : panel.win.fs(14)
                    font.weight: Font.DemiBold
                }
            }
            PC3.Label {
                Layout.fillWidth: true
                text: panel.item ? panel.item.countLabel : ""
                color: "#8e8e93"
                font.pixelSize: panel.win.fs(12)
                elide: Text.ElideRight
            }
            Chip {
                visible: !!panel.cur && panel.cur.set.length > 1
                text: panel.island.tr("Skip")
                fontScale: panel.win.fontScale
                pillScale: panel.win.pillScale
                onClicked: panel.island.adhkarSkip()
            }
            Chip {
                text: panel.island.tr("Close")
                fontScale: panel.win.fontScale
                pillScale: panel.win.pillScale
                onClicked: panel.island.closeAdhkar()
            }
        }
    }

    // After the last dhikr.
    PC3.Label {
        anchors.centerIn: parent
        visible: !!panel.island.adhkarDone
        text: panel.island.adhkarDone
        color: panel.accent
        font.pixelSize: panel.win.fs(26)
        font.weight: Font.DemiBold
    }
}
