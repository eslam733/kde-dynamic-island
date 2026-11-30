#!/bin/sh
# Run once by the widget on its first start. A KDE Store install never runs install.sh, so this
# adds the "Dynamic Island Settings" start-menu entry if there isn't one yet.
HERE=$(cd "$(dirname "$0")" && pwd)
APPS="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
ENTRY="$APPS/dynamic-island-settings.desktop"
[ -e "$ENTRY" ] && exit 0
mkdir -p "$APPS"
cat > "$ENTRY" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Dynamic Island Settings
Comment=Health reminders and other options for the Dynamic Island
Icon=configure
Exec=sh "$HERE/dynamic-island-settings"
Categories=Settings;DesktopSettings;
Keywords=island;reminder;water;stand;eyes;posture;prayer;claude;
DESKTOP
(kbuildsycoca6 || kbuildsycoca5) >/dev/null 2>&1
exit 0
