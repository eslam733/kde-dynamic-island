#include "Settings.h"
#include <QQmlContext>
#include <QQmlEngine>
#include <QQmlExpression>
#include <QTemporaryDir>
#include <QTest>

class TestSettings : public QObject
{
    Q_OBJECT
private slots:
    void defaultsComeFromMainXml()
    {
        QTemporaryDir dir;
        QSettings store(dir.filePath("s.ini"), QSettings::IniFormat);
        Settings s(&store);
        QCOMPARE(s.value("topMargin").toInt(), 6);
        QCOMPARE(s.value("hideWhenIdle").typeId(), QMetaType::Bool);
        QCOMPARE(s.value("language").toString(), QStringLiteral("auto"));
        QVERIFY(Settings::defaults().size() >= 59);
    }
    void changesAreKept()
    {
        QTemporaryDir dir;
        {
            QSettings store(dir.filePath("s.ini"), QSettings::IniFormat);
            Settings s(&store);
            // A change from QML, as Logic.qml makes it (it goes through updateValue).
            QQmlEngine engine;
            engine.rootContext()->setContextProperty("cfg", &s);
            QQmlExpression expr(engine.rootContext(), nullptr, "cfg.topMargin = 12");
            expr.evaluate();
            QVERIFY(!expr.hasError());
            QCOMPARE(s.value("topMargin").toInt(), 12);
        }
        QSettings store(dir.filePath("s.ini"), QSettings::IniFormat);
        Settings again(&store);
        QCOMPARE(again.value("topMargin").toInt(), 12);
    }
    void kdeConnectStaysOff()
    {
        QTemporaryDir dir;
        QSettings store(dir.filePath("s.ini"), QSettings::IniFormat);
        store.setValue("phoneEnabled", true);
        Settings s(&store);
        QCOMPARE(s.value("phoneEnabled").toBool(), false);
        QCOMPARE(s.value("firstRunDone").toBool(), true);
    }
    void storedStringsGetTheirType()
    {
        QTemporaryDir dir;
        QSettings store(dir.filePath("s.ini"), QSettings::IniFormat);
        store.setValue("hideWhenIdle", QStringLiteral("true"));
        Settings s(&store);
        QCOMPARE(s.value("hideWhenIdle").typeId(), QMetaType::Bool);
        QCOMPARE(s.value("hideWhenIdle").toBool(), true);
    }
};

QTEST_GUILESS_MAIN(TestSettings)
#include "tst_settings.moc"
