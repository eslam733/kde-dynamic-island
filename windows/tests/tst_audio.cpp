#include "ConsentStore.h"
#include <QTest>

class TestAudio : public QObject
{
    Q_OBJECT
private slots:
    void nonPackagedAppInUse()
    {
        QList<ConsentEntry> entries = {{"C:#Program Files#Zoom#Zoom.exe", 133000000000000000ULL, 0}};
        QCOMPARE(consentInUse(entries), QStringLiteral("Zoom"));
    }
    void stoppedIsNotInUse()
    {
        QList<ConsentEntry> entries = {{"C:#Apps#rec.exe", 133000000000000000ULL, 133000000000000100ULL}};
        QCOMPARE(consentInUse(entries), QString());
    }
    void neverUsedIsNotInUse()
    {
        QList<ConsentEntry> entries = {{"C:#Apps#rec.exe", 0, 0}};
        QCOMPARE(consentInUse(entries), QString());
    }
    void packagedAppName()
    {
        QCOMPARE(consentClientName("Microsoft.WindowsCamera_8wekyb3d8bbwe"), QStringLiteral("Microsoft.WindowsCamera"));
    }
};

QTEST_GUILESS_MAIN(TestAudio)
#include "tst_audio.moc"
