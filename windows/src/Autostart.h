// Start at login: the DynamicIsland value under HKCU\Software\Microsoft\Windows\CurrentVersion\Run.
#pragma once
#include <QObject>
#include <QtQml/qqml.h>

class Autostart : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY enabledChanged)
public:
    using QObject::QObject;
    static bool isEnabled();
    static void apply(bool on);
    bool enabled() const { return isEnabled(); }
    void setEnabled(bool on);
signals:
    void enabledChanged();
};
