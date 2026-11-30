#!/usr/bin/env bash
# Installs (or updates) the Dynamic Island widget and turns it on.
set -euo pipefail

ID=org.salah.dynamicisland
PKG="$(cd "$(dirname "$0")" && pwd)/$ID"

kpackagetool5 -t Plasma/Applet -u "$PKG" 2>/dev/null || kpackagetool5 -t Plasma/Applet -i "$PKG"

# The island replaces KDE's own volume/brightness pop-up.
kwriteconfig5 --file plasmarc --group OSD --key Enabled false

# Restart Plasma so it picks up the new code and the setting above.
if systemctl --user is-active --quiet plasma-plasmashell; then
    systemctl --user restart plasma-plasmashell
else
    kquitapp5 plasmashell || true
    setsid kstart5 plasmashell >/dev/null 2>&1 &
fi

# Wait for Plasma, then add the island to the desktop once.
for _ in $(seq 1 30); do
    qdbus org.kde.plasmashell /PlasmaShell >/dev/null 2>&1 && break
    sleep 1
done
qdbus org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "
var found = false;
desktops().forEach(function (d) { d.widgets().forEach(function (w) { if (w.type == '$ID') found = true; }); });
if (!found) { desktops()[0].addWidget('$ID', 0, 0, 16, 16); }
" >/dev/null
echo "Dynamic Island installed."
