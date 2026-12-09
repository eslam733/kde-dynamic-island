/*
 * Dynamic Island for Windows: the shared island QML (ui/) with Windows backends.
 *
 *   DynamicIsland.exe                  run (one copy at a time)
 *   DynamicIsland.exe --selftest       load everything, show every face, exit 1 on any QML warning
 *   DynamicIsland.exe --uninstall      remove start-at-login and the Claude Code hooks (uninstaller)
 *   DynamicIsland.exe --fake-power 35,0   pretend to have a battery (35 %, unplugged), for testing
 *   DynamicIsland.exe --qml-dir PATH   load qml/ and ui/ from PATH (development)
 */
#include "Autostart.h"
#include "IconProvider.h"
#include "Settings.h"
#include "Tray.h"
#include <QApplication>
#include <QDateTime>
#include <QFont>
#include <QSettings>
#include <QDir>
#include <QFile>
#include <QLockFile>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QIcon>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QTextStream>
#include <QTimer>
#include <QtQml/QQmlExtensionPlugin>
#include <windows.h>

Q_IMPORT_QML_PLUGIN(org_kde_kirigamiPlugin)
Q_IMPORT_QML_PLUGIN(org_kde_plasma_componentsPlugin)
Q_IMPORT_QML_PLUGIN(org_kde_kquickcontrolsaddonsPlugin)

namespace {
int qmlWarnings = 0;
QFile *logFile = nullptr;

// Warnings that come from the shared QML and show on Plasma 6 too; they don't fail the self-test.
bool knownSharedWarning(const QString &message)
{
    return message.contains(QLatin1String("Final member focus is overridden in class ClaudeBridge"));
}

void logMessage(QtMsgType type, const QMessageLogContext &context, const QString &message)
{
    // QtInfoMsg sorts after the warning types in QtMsgType, so name each one.
    const bool problem = type == QtWarningMsg || type == QtCriticalMsg || type == QtFatalMsg;
    if (problem && !knownSharedWarning(message)) {
        ++qmlWarnings;
    }
    const char *level = type == QtDebugMsg ? "debug" : type == QtInfoMsg ? "info"
        : type == QtWarningMsg ? "warning" : type == QtCriticalMsg ? "critical" : "fatal";
    QString line = QStringLiteral("%1 %2: %3").arg(QDateTime::currentDateTime().toString(Qt::ISODateWithMs),
                                                   QLatin1String(level), message);
    if (context.file) {
        line += QStringLiteral(" (%1:%2)").arg(QLatin1String(context.file)).arg(context.line);
    }
    if (logFile) {
        QTextStream(logFile) << line << '\n';
        logFile->flush();
    }
    OutputDebugStringW(reinterpret_cast<const wchar_t *>((line + QLatin1Char('\n')).utf16()));
    fprintf(stderr, "%s\n", qPrintable(line));
}

QString argValue(const QStringList &args, const QString &name)
{
    const int i = args.indexOf(name);
    return i >= 0 && i + 1 < args.size() ? args.at(i + 1) : QString();
}
}

// SelfTest.qml calls done() after its last step.
class SelfTestControl : public QObject
{
    Q_OBJECT
public:
    Q_INVOKABLE void done()
    {
        fprintf(stderr, "selftest: finished, %d warning(s)\n", qmlWarnings);
        QCoreApplication::exit(qmlWarnings ? 1 : 0);
    }
};

int main(int argc, char *argv[])
{
    // OpenGL draws transparent windows on every Windows GPU (and in VMs, through Mesa's
    // software renderer that windeployqt ships). QSG_RHI_BACKEND overrides it.
    if (qEnvironmentVariableIsEmpty("QSG_RHI_BACKEND")) {
        QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);
    }
    QQuickWindow::setDefaultAlphaBuffer(true);
    QApplication app(argc, argv);
    QApplication::setOrganizationName(QStringLiteral("eslam733"));
    QApplication::setApplicationName(QStringLiteral("DynamicIsland"));
    QApplication::setApplicationVersion(QStringLiteral(APP_VERSION));
    QApplication::setQuitOnLastWindowClosed(false);
    QApplication::setFont(QFont(QStringLiteral("Segoe UI"), 10));
    // The shared QML styles its own controls, which Windows' native style refuses.
    QQuickStyle::setStyle(QStringLiteral("Fusion"));

    const QStringList args = app.arguments();
    const QString appDir = QCoreApplication::applicationDirPath();
    const QString python = appDir + QStringLiteral("/python/python.exe");
    const QString claudeScript = appDir + QStringLiteral("/claude/island-claude.py");

    if (args.contains(QStringLiteral("--uninstall"))) {
        Autostart::apply(false);
        if (QFile::exists(python)) {
            QProcess::execute(python, {claudeScript, QStringLiteral("uninstall")});
        }
        return 0;
    }

    const bool selfTest = args.contains(QStringLiteral("--selftest"));
    app.setProperty("fakePower", argValue(args, QStringLiteral("--fake-power")));

    const QString dataDir = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
    QDir().mkpath(dataDir);
    QLockFile lock(dataDir + QStringLiteral("/running.lock"));
    if (!selfTest && !lock.tryLock(100)) {
        return 0;   // already running
    }
    QFile log(dataDir + (selfTest ? QStringLiteral("/selftest.log") : QStringLiteral("/island.log")));
    if (log.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
        logFile = &log;
    }
    qInstallMessageHandler(logMessage);

    // Start at login: on from the first run until the user turns it off in Settings.
    QSettings state;
    if (!selfTest && !state.value(QStringLiteral("autostartChosen")).toBool()) {
        Autostart::apply(true);
        state.setValue(QStringLiteral("autostartChosen"), true);
    }

    const QString qmlDir = argValue(args, QStringLiteral("--qml-dir")).isEmpty()
        ? appDir : argValue(args, QStringLiteral("--qml-dir"));

    // Icons by name (icon.name in Qt Quick Controls) come from the bundled Breeze icons.
    QIcon::setFallbackSearchPaths({appDir + QStringLiteral("/icons")});

    Settings settings;
    QQmlApplicationEngine engine;
    engine.addImageProvider(QStringLiteral("icon"), new IconProvider(appDir + QStringLiteral("/icons")));
    QQmlContext *context = engine.rootContext();
    context->setContextProperty(QStringLiteral("settings"), &settings);
    context->setContextProperty(QStringLiteral("pythonPath"), QDir::toNativeSeparators(python));
    context->setContextProperty(QStringLiteral("selfTest"), selfTest);
    SelfTestControl selfTestControl;
    context->setContextProperty(QStringLiteral("selfTestControl"), &selfTestControl);
    context->setContextProperty(QStringLiteral("appVersion"), QStringLiteral(APP_VERSION));

    Tray tray(appDir + QStringLiteral("/icons/dynamic-island.png"));
    context->setContextProperty(QStringLiteral("tray"), &tray);

    engine.load(QUrl::fromLocalFile(qmlDir + QStringLiteral("/qml/main.qml")));
    if (engine.rootObjects().isEmpty()) {
        return 2;
    }
    if (selfTest) {
        // Fails if the last step never ran (slow start, a step that threw).
        QTimer::singleShot(120000, &app, []() {
            fprintf(stderr, "selftest: did not finish, %d warning(s)\n", qmlWarnings);
            QCoreApplication::exit(1);
        });
    }
    return app.exec();
}

#include "main.moc"
