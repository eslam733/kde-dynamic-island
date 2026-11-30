#!/usr/bin/env bash
# Removes the Dynamic Island and gives KDE its own pop-ups back.
set -uo pipefail

ID=org.eslam.dynamicisland

qdbus org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "
desktops().forEach(function (d) { d.widgets().forEach(function (w) { if (w.type == '$ID') w.remove(); }); });
" >/dev/null
kpackagetool5 -t Plasma/Applet -r "$ID"
rm -f "$HOME/.local/bin/dynamic-island-settings" "$HOME/.local/share/applications/dynamic-island-settings.desktop"
kbuildsycoca5 >/dev/null 2>&1 || true
kwriteconfig5 --file plasmarc --group OSD --key Enabled --delete
# Turn off the Do Not Disturb the island switched on (only if it is the island's "until 2100").
if kreadconfig5 --file plasmanotifyrc --group DoNotDisturb --key Until | grep -q '^2100'; then
    kwriteconfig5 --file plasmanotifyrc --group DoNotDisturb --key Until --delete
fi
systemctl --user restart plasma-plasmashell 2>/dev/null || { kquitapp5 plasmashell; setsid kstart5 plasmashell >/dev/null 2>&1 & }
echo "Dynamic Island removed."
