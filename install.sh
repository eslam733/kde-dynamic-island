#!/usr/bin/env bash
# Installs (or updates) the Dynamic Island widget and turns it on.
set -euo pipefail

ID=org.eslam.dynamicisland
PKG="$(cd "$(dirname "$0")" && pwd)/$ID"
OLD_ID=org.salah.dynamicisland   # the widget's ID in early versions

# Remove the old-ID widget if an early version is installed.
if kpackagetool5 -t Plasma/Applet -l 2>/dev/null | grep -qx "$OLD_ID"; then
    qdbus org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "
desktops().forEach(function (d) { d.widgets().forEach(function (w) { if (w.type == '$OLD_ID') w.remove(); }); });
" >/dev/null || true
    kpackagetool5 -t Plasma/Applet -r "$OLD_ID" >/dev/null || true
fi

kpackagetool5 -t Plasma/Applet -u "$PKG" >/dev/null 2>&1 || kpackagetool5 -t Plasma/Applet -i "$PKG"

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
# Start-menu entry that opens the island's settings.
mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications"
install -m 755 "$(dirname "$PKG")/dynamic-island-settings" "$HOME/.local/bin/dynamic-island-settings"
cat > "$HOME/.local/share/applications/dynamic-island-settings.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Dynamic Island Settings
Comment=Health reminders and other options for the Dynamic Island
Icon=configure
Exec=$HOME/.local/bin/dynamic-island-settings
Categories=Settings;DesktopSettings;
Keywords=island;reminder;water;stand;eyes;posture;
DESKTOP
kbuildsycoca5 >/dev/null 2>&1 || true

echo "Dynamic Island installed."
