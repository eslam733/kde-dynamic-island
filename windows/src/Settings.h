// The island's settings for Logic.qml (`cfg`): every entry of shared/contents/config/main.xml,
// with its default, stored in the registry (HKCU\Software\eslam733\DynamicIsland).
#pragma once
#include <QQmlPropertyMap>
#include <QSettings>

class Settings : public QQmlPropertyMap
{
    Q_OBJECT
public:
    // `store` is where values live; the app passes nullptr for the registry, tests an ini file.
    explicit Settings(QSettings *store = nullptr, QObject *parent = nullptr);
    ~Settings() override;

    // Every key with its default, in main.xml order.
    static QList<QPair<QString, QVariant>> defaults();

protected:
    QVariant updateValue(const QString &key, const QVariant &input) override;

private:
    QSettings *m_store;
    bool m_ownStore;
};
