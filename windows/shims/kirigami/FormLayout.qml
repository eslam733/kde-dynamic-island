// Kirigami.FormLayout for the settings window: each child in a row, with its
// Kirigami.FormData.label on the left; children marked FormData.isSection become headings.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: form
    default property alias content: holder.data
    implicitWidth: grid.implicitWidth
    implicitHeight: grid.implicitHeight

    Item { id: holder; visible: false }

    GridLayout {
        id: grid
        anchors.left: parent.left
        anchors.right: parent.right
        columns: 2
        columnSpacing: 12
        rowSpacing: 8
    }

    Component {
        id: labelComponent
        Label {
            property Item buddy
            property bool section: false
            visible: buddy ? buddy.visible : true
            font.bold: section
            font.pointSize: section ? Qt.application.font.pointSize * 1.15 : Qt.application.font.pointSize
            topPadding: section ? 14 : 0
            horizontalAlignment: section ? Text.AlignLeft : Text.AlignRight
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            Layout.columnSpan: section ? 2 : 1
            Layout.fillWidth: section
            wrapMode: Text.Wrap
            Layout.maximumWidth: section ? -1 : 260
        }
    }

    Component.onCompleted: {
        const items = [];
        for (let i = 0; i < holder.children.length; ++i) {
            items.push(holder.children[i]);
        }
        for (const item of items) {
            const data = FormDataReader.of(item) || { label: "", isSection: false };
            if (data.isSection) {
                if (data.label) {
                    labelComponent.createObject(grid, { text: data.label, section: true, buddy: item });
                }
                // A section separator itself takes no row.
                item.parent = holder;
                continue;
            }
            const label = labelComponent.createObject(grid, { text: data.label || "", buddy: item });
            item.parent = grid;
            item.Layout.fillWidth = item.Layout.fillWidth || false;
        }
    }
}
