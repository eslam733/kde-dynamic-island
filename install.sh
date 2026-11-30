#!/usr/bin/env bash
# Installs (or updates) the Dynamic Island widget for the running Plasma version (5 or 6),
# adds it to the desktop and the start menu, and restarts the Plasma shell.
set -euo pipefail

ID=org.eslam.dynamicisland
OLD_ID=org.salah.dynamicisland   # the widget's ID in early versions
HERE="$(cd "$(dirname "$0")" && pwd)"

# ---------------------------------------------------------------- which Plasma?
PLASMA=$(plasmashell --version 2>/dev/null | grep -oE '[0-9]+' | head -1 || true)
case "$PLASMA" in
    5) KPKG=kpackagetool5; KWRITE=kwriteconfig5; SYCOCA=kbuildsycoca5 ;;
    6) KPKG=kpackagetool6; KWRITE=kwriteconfig6; SYCOCA=kbuildsycoca6 ;;
    *) echo "KDE Plasma 5 or 6 is needed (plasmashell --version said: '${PLASMA:-nothing}')." >&2; exit 1 ;;
esac
echo "Plasma $PLASMA found."

plasma_script() {   # runs a Plasma desktop script (works without qdbus, whose name differs by distro)
    dbus-send --session --type=method_call --dest=org.kde.plasmashell /PlasmaShell \
        org.kde.PlasmaShell.evaluateScript "string:$1" >/dev/null
}

# ---------------------------------------------------------------- build the package
# The shared code plus the files for this Plasma version.
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
PKG="$BUILD/$ID"
mkdir -p "$PKG"
cp -r "$HERE/shared/." "$PKG/"
cp -r "$HERE/plasma$PLASMA/." "$PKG/"

# ---------------------------------------------------------------- install
# Remove the old-ID widget if an early version is installed.
if $KPKG -t Plasma/Applet -l 2>/dev/null | grep -qx "$OLD_ID"; then
    plasma_script "desktops().forEach(function (d) { d.widgets().forEach(function (w) { if (w.type == '$OLD_ID') w.remove(); }); });" || true
    $KPKG -t Plasma/Applet -r "$OLD_ID" >/dev/null || true
fi

$KPKG -t Plasma/Applet -u "$PKG" >/dev/null 2>&1 || $KPKG -t Plasma/Applet -i "$PKG"

# The island replaces KDE's own volume/brightness pop-up.
$KWRITE --file plasmarc --group OSD --key Enabled false

# Restart Plasma so it picks up the new code and the setting above.
if systemctl --user is-active --quiet plasma-plasmashell; then
    systemctl --user restart plasma-plasmashell
else
    pkill -x plasmashell || true
    sleep 1
    setsid plasmashell >/dev/null 2>&1 < /dev/null &
fi

# Wait for Plasma, then add the island to the desktop once.
for _ in $(seq 1 30); do
    dbus-send --session --print-reply --dest=org.freedesktop.DBus /org/freedesktop/DBus \
        org.freedesktop.DBus.NameHasOwner string:org.kde.plasmashell 2>/dev/null | grep -q true && break
    sleep 1
done
sleep 2
plasma_script "var found = false;
desktops().forEach(function (d) { d.widgets().forEach(function (w) { if (w.type == '$ID') found = true; }); });
if (!found) { desktops()[0].addWidget('$ID', 0, 0, 16, 16); }"

# Start-menu entry that opens the island's settings.
mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications"
install -m 755 "$HERE/shared/contents/bin/dynamic-island-settings" "$HOME/.local/bin/dynamic-island-settings"
cat > "$HOME/.local/share/applications/dynamic-island-settings.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Dynamic Island Settings
Comment=Health reminders and other options for the Dynamic Island
Icon=configure
Exec=$HOME/.local/bin/dynamic-island-settings
Categories=Settings;DesktopSettings;
Keywords=island;reminder;water;stand;eyes;posture;prayer;
DESKTOP
$SYCOCA >/dev/null 2>&1 || true

echo "Dynamic Island installed."
