// A global shortcut (RegisterHotKey), "Win+Alt+C" by default.
#pragma once
#include <QAbstractNativeEventFilter>
#include <QObject>
#include <QtQml/qqml.h>

class HotKey : public QObject, public QAbstractNativeEventFilter
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString sequence READ sequence WRITE setSequence NOTIFY sequenceChanged)
    Q_PROPERTY(bool registered READ registered NOTIFY sequenceChanged)
public:
    explicit HotKey(QObject *parent = nullptr);
    ~HotKey() override;
    QString sequence() const { return m_sequence; }
    void setSequence(const QString &sequence);
    bool registered() const { return m_registered; }
    bool nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result) override;
signals:
    void activated();
    void sequenceChanged();
private:
    void unregister();
    QString m_sequence;
    bool m_registered = false;
    int m_id;
};
