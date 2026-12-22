// Who is using the microphone or camera, from Windows' privacy records
// (HKCU\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\<cap>).
// Pure, unit-tested; Audio.cpp reads the registry.
#pragma once
#include <QList>
#include <QString>

struct ConsentEntry {
    QString key;                // e.g. "C:#Program Files#Zoom#Zoom.exe" or "Microsoft.WindowsCamera_8wekyb3d8bbwe"
    quint64 lastUsedStart = 0;  // FILETIME
    quint64 lastUsedStop = 0;   // 0 while in use
};

// A readable app name for an entry's key: "Zoom", "Microsoft.WindowsCamera".
QString consentClientName(const QString &key);

// The name of the first app that is using the device now, or an empty string.
QString consentInUse(const QList<ConsentEntry> &entries);
