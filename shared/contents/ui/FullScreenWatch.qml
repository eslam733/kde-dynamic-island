// Says whether the window in front on one screen is full screen (a film, a game, a slideshow).
import QtQuick 2.15
import org.kde.taskmanager 0.1 as TaskManager

Item {
    id: watch
    property rect screenRect
    readonly property bool active: fullScreenCount > 0
    property int fullScreenCount: 0

    TaskManager.TasksModel {
        id: tasks
        filterByScreen: true
        screenGeometry: watch.screenRect
        groupMode: TaskManager.TasksModel.GroupDisabled
    }

    Instantiator {
        id: entries
        model: tasks
        delegate: QtObject {
            readonly property bool fullScreenInFront: !!model.IsActive && !!model.IsFullScreen && !model.IsMinimized
            onFullScreenInFrontChanged: watch.recount()
            Component.onDestruction: Qt.callLater(watch.recount)
        }
        onObjectAdded: watch.recount()
        onObjectRemoved: watch.recount()
    }

    function recount() {
        let n = 0;
        for (let i = 0; i < entries.count; i++) {
            const entry = entries.objectAt(i);
            if (entry && entry.fullScreenInFront) {
                n++;
            }
        }
        fullScreenCount = n;
    }
}
