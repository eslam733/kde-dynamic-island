// Runs the programs src.run() asks for (see qml/commands.js) and plays sounds.
#pragma once
#include <QJSValue>
#include <QObject>
#include <QtQml/qqml.h>

class QSoundEffect;

class Shell : public QObject
{
    Q_OBJECT
    QML_ELEMENT
public:
    explicit Shell(QObject *parent = nullptr);
    // Starts `program` with `args` (no console window); `callback(stdout)` when it ends, if given.
    Q_INVOKABLE void start(const QString &program, const QStringList &args, const QJSValue &callback);
    // Plays a .wav file; Linux sound names (complete.oga, ...) map to Windows' own sounds.
    Q_INVOKABLE void playSound(const QString &file);
    // Self-test: saves the top middle of the main screen (where the island is) as <name>.png in
    // the app's data folder, under "shots".
    Q_INVOKABLE QString screenshot(const QString &name);
    // Opens a folder or file in its app (Explorer for folders).
    Q_INVOKABLE void open(const QString &path);
private:
    QSoundEffect *m_sound = nullptr;
};
