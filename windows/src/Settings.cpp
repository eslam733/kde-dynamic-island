#include "Settings.h"

namespace {
// Values that don't apply on Windows: KDE Connect, KDE's popups, the Plasma first-run questions.
const QHash<QString, QVariant> &forced()
{
    static const QHash<QString, QVariant> values = {
        {QStringLiteral("phoneEnabled"), false},
        {QStringLiteral("hideKdePopups"), false},
        {QStringLiteral("updateAlerts"), false},
        {QStringLiteral("heatWarnings"), false},
        {QStringLiteral("firstRunDone"), true},
    };
    return values;
}

// QSettings in the registry stores everything as strings; turn them back into the default's type.
QVariant typedLike(const QVariant &stored, const QVariant &like)
{
    if (!stored.isValid()) {
        return like;
    }
    switch (like.typeId()) {
    case QMetaType::Bool:
        if (stored.typeId() == QMetaType::QString) {
            return stored.toString() == QLatin1String("true") || stored.toString() == QLatin1String("1");
        }
        return stored.toBool();
    case QMetaType::Int:
        return stored.toInt();
    case QMetaType::Double:
        return stored.toDouble();
    case QMetaType::QStringList:
        return stored.toStringList();
    default:
        return stored.toString();
    }
}
}

QList<QPair<QString, QVariant>> Settings::defaults()
{
    static const QList<QPair<QString, QVariant>> list = {
#include "defaults.inc"
    };
    return list;
}

Settings::Settings(QSettings *store, QObject *parent)
    : QQmlPropertyMap(this, parent)
    , m_store(store ? store : new QSettings(QStringLiteral("eslam733"), QStringLiteral("DynamicIsland")))
    , m_ownStore(!store)
{
    for (const auto &[key, fallback] : defaults()) {
        QVariant value = typedLike(m_store->value(key), fallback);
        if (forced().contains(key)) {
            value = forced().value(key);
        }
        insert(key, value);
    }
}

Settings::~Settings()
{
    m_store->sync();
    if (m_ownStore) {
        delete m_store;
    }
}

QVariant Settings::updateValue(const QString &key, const QVariant &input)
{
    if (forced().contains(key)) {
        return forced().value(key);
    }
    m_store->setValue(key, input);
    return input;
}
