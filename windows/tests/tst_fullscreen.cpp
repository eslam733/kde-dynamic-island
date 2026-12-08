#include "FullScreenRule.h"
#include <QTest>

class TestFullScreen : public QObject
{
    Q_OBJECT
    const QRect monitor{0, 0, 1920, 1080};
private slots:
    void videoCoveringMonitorIsFullScreen()
    {
        QVERIFY(isFullScreen(QRect(0, 0, 1920, 1080), monitor, "Chrome_WidgetWin_1", 2));
    }
    void desktopAndMaximisedAreNotFullScreen()
    {
        QVERIFY(!isFullScreen(QRect(0, 0, 1920, 1080), monitor, "Progman", 2));
        QVERIFY(!isFullScreen(QRect(0, 0, 1920, 1080), monitor, "WorkerW", 2));
        // A maximised window spills 8 px past the work area but leaves the taskbar visible.
        QVERIFY(!isFullScreen(QRect(-8, -8, 1936, 1056), monitor, "Notepad", 2));
    }
    void d3dFullScreenState()
    {
        QVERIFY(isFullScreen(QRect(100, 100, 800, 600), monitor, "UnityWndClass", QunsRunningD3DFullScreen));
        QVERIFY(isFullScreen(QRect(100, 100, 800, 600), monitor, "PPTFrameClass", QunsPresentationMode));
    }
    void otherMonitorWindowDoesNotCount()
    {
        QVERIFY(!isFullScreen(QRect(1920, 0, 1920, 1080), monitor, "Chrome_WidgetWin_1", 2));
        QVERIFY(!isFullScreen(QRect(1920, 0, 1920, 1080), monitor, "Game", QunsRunningD3DFullScreen));
    }
};

QTEST_GUILESS_MAIN(TestFullScreen)
#include "tst_fullscreen.moc"
