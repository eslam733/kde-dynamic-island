#include "MediaState.h"
#include <QTest>

class TestMedia : public QObject
{
    Q_OBJECT
    static MediaSnapshot snap(const QString &title, int status, double len = 0, double pos = 0)
    {
        MediaSnapshot s;
        s.title = title;
        s.status = status;
        s.lengthUs = len;
        s.positionUs = pos;
        return s;
    }
private slots:
    void playingWithTitleIsPlayer() { QVERIFY(isPlayer(snap("Song", MediaPlaying, 200e6, 10e6))); }
    void pausedMidwayIsPlayer() { QVERIFY(isPlayer(snap("Song", MediaPaused, 200e6, 10e6))); }
    void sessionWithoutTitleIsNotAPlayer()
    {
        QVERIFY(!isPlayer(snap("", MediaPlaying)));
        QVERIFY(!isPlayer(snap("   ", MediaPaused)));
    }
    void finishedClipIsNotAPlayer() { QVERIFY(!isPlayer(snap("Clip", MediaPaused, 5e6, 4.9e6))); }
    void stoppedIsNotAPlayer()
    {
        QVERIFY(!isPlayer(snap("Song", MediaStopped)));
        QVERIFY(!isPlayer(snap("Song", MediaClosed)));
    }
};

QTEST_GUILESS_MAIN(TestMedia)
#include "tst_media.moc"
