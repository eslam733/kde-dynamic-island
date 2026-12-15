#include "ConsentStore.h"

QString consentClientName(const QString &key)
{
    QString name = key;
    name.replace(QLatin1Char('#'), QLatin1Char('\\'));
    const int slash = name.lastIndexOf(QLatin1Char('\\'));
    if (slash >= 0) {
        name = name.mid(slash + 1);
        if (name.endsWith(QLatin1String(".exe"), Qt::CaseInsensitive)) {
            name.chop(4);
        }
        return name;
    }
    // A packaged app: "<name>_<publisher hash>".
    const int underscore = name.lastIndexOf(QLatin1Char('_'));
    return underscore > 0 ? name.left(underscore) : name;
}

QString consentInUse(const QList<ConsentEntry> &entries)
{
    for (const ConsentEntry &e : entries) {
        if (e.lastUsedStart > 0 && e.lastUsedStop == 0) {
            return consentClientName(e.key);
        }
    }
    return QString();
}
