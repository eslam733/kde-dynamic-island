#!/usr/bin/env bash
# Removes the Dynamic Island and gives KDE its own pop-ups back.
set -uo pipefail

ID=org.eslam.dynamicisland
PLASMA=$(plasmashell --version 2>/dev/null | grep -oE '[0-9]+' | head -1)
if [ "$PLASMA" = 6 ]; then KPKG=kpackagetool6; KWRITE=kwriteconfig6; KREAD=kreadconfig6; SYCOCA=kbuildsycoca6
else KPKG=kpackagetool5; KWRITE=kwriteconfig5; KREAD=kreadconfig5; SYCOCA=kbuildsycoca5; fi

dbus-send --session --type=method_call --dest=org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript \
    "string:desktops().forEach(function (d) { d.widgets().forEach(function (w) { if (w.type == '$ID') w.remove(); }); });"
# Take the island's hooks and status line out of Claude Code's settings (if they were added).
CLAUDE_HELPER="${XDG_DATA_HOME:-$HOME/.local/share}/plasma/plasmoids/$ID/contents/claude/island-claude.py"
[ -f "$CLAUDE_HELPER" ] && python3 "$CLAUDE_HELPER" uninstall >/dev/null 2>&1
$KPKG -t Plasma/Applet -r "$ID"
rm -f "$HOME/.local/bin/dynamic-island-settings" "$HOME/.local/share/applications/dynamic-island-settings.desktop"
$SYCOCA >/dev/null 2>&1 || true
$KWRITE --file plasmarc --group OSD --key Enabled --delete
# Turn off the Do Not Disturb the island switched on (only if it is the island's "until 2100").
if $KREAD --file plasmanotifyrc --group DoNotDisturb --key Until | grep -q '^2100'; then
    $KWRITE --file plasmanotifyrc --group DoNotDisturb --key Until --delete
fi
systemctl --user restart plasma-plasmashell 2>/dev/null || { pkill -x plasmashell; sleep 1; setsid plasmashell >/dev/null 2>&1 < /dev/null & }
echo "Dynamic Island removed."
