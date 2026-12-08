#include "Shell.h"
#include <QDesktopServices>
#include <QDir>
#include <QGuiApplication>
#include <QPixmap>
#include <QScreen>
#include <QStandardPaths>
#include <QFileInfo>
#include <QProcess>
#include <QSoundEffect>
#include <QTimer>
#include <QUrl>
#include <windows.h>

Shell::Shell(QObject *parent)
    : QObject(parent)
{
}

void Shell::start(const QString &program, const QStringList &args, const QJSValue &callback)
{
    auto *process = new QProcess(this);
    process->setProgram(program);
    process->setArguments(args);
    // Output is read as UTF-8 below; the bundled Python would otherwise write the ANSI code page.
    QProcessEnvironment environment = QProcessEnvironment::systemEnvironment();
    environment.insert(QStringLiteral("PYTHONUTF8"), QStringLiteral("1"));
    process->setProcessEnvironment(environment);
    process->setCreateProcessArgumentsModifier([](QProcess::CreateProcessArguments *a) {
        a->flags |= CREATE_NO_WINDOW;
    });
    // A detached terminal (wt.exe) must outlive us and needs its own window.
    const bool detached = QFileInfo(program).fileName().compare(QLatin1String("wt.exe"), Qt::CaseInsensitive) == 0;
    if (detached) {
        QProcess::startDetached(program, args);
        process->deleteLater();
        return;
    }
    QJSValue cb = callback;
    auto finish = [process, cb]() mutable {
        if (cb.isCallable()) {
            cb.call({QJSValue(QString::fromUtf8(process->readAllStandardOutput()))});
        }
        process->deleteLater();
    };
    connect(process, &QProcess::finished, this, finish);
    connect(process, &QProcess::errorOccurred, this, [process, finish](QProcess::ProcessError error) mutable {
        if (error == QProcess::FailedToStart) {
            finish();
        }
    });
    QTimer::singleShot(60000, process, [process]() { process->kill(); });
    process->start();
}

void Shell::playSound(const QString &file)
{
    static const QHash<QString, QString> windowsSounds = {
        {QStringLiteral("alarm-clock-elapsed.oga"), QStringLiteral("Alarm01.wav")},
        {QStringLiteral("complete.oga"), QStringLiteral("Windows Notify System Generic.wav")},
        {QStringLiteral("message.oga"), QStringLiteral("Windows Notify Messaging.wav")},
    };
    QString path = file;
    const QString name = QFileInfo(file).fileName();
    if (windowsSounds.contains(name)) {
        wchar_t windir[MAX_PATH] = {};
        GetWindowsDirectoryW(windir, MAX_PATH);
        path = QString::fromWCharArray(windir) + QStringLiteral("\\Media\\") + windowsSounds.value(name);
    }
    if (!QFileInfo::exists(path)) {
        return;
    }
    if (!path.endsWith(QLatin1String(".wav"), Qt::CaseInsensitive)) {
        // An adhan in mp3 or similar: let Windows' player handle it.
        QDesktopServices::openUrl(QUrl::fromLocalFile(path));
        return;
    }
    if (!m_sound) {
        m_sound = new QSoundEffect(this);
    }
    m_sound->setSource(QUrl::fromLocalFile(path));
    m_sound->play();
}

void Shell::open(const QString &path)
{
    QDesktopServices::openUrl(QUrl::fromLocalFile(path));
}

QString Shell::screenshot(const QString &name)
{
    QScreen *screen = QGuiApplication::primaryScreen();
    if (!screen) {
        return QString();
    }
    const QRect area = screen->geometry();
    const int width = qMin(area.width(), 900);
    const QPixmap shot = screen->grabWindow(0, (area.width() - width) / 2, 0, width, qMin(area.height(), 520));
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation) + QStringLiteral("/shots");
    QDir().mkpath(dir);
    const QString path = dir + QLatin1Char('/') + name + QStringLiteral(".png");
    shot.save(path);
    return path;
}
