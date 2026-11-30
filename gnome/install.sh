#!/usr/bin/env bash
# Installs (or updates) the Dynamic Island GNOME Shell extension for the current user.
set -euo pipefail

UUID=dynamic-island@eslam733.github.io
HERE="$(cd "$(dirname "$0")" && pwd)"
DEST="${XDG_DATA_HOME:-$HOME/.local/share}/gnome-shell/extensions/$UUID"

if ! command -v gnome-shell >/dev/null; then
    echo "GNOME Shell is needed (gnome-shell was not found)." >&2
    exit 1
fi
echo "$(gnome-shell --version) found."

# Copy the extension, replacing an older copy.
rm -rf "${DEST:?}"
mkdir -p "$DEST"
cp -r "$HERE/$UUID/." "$DEST/"

# The prayer-time math is shared with the KDE build: turn its QML JavaScript library into an
# ES module (drop the ".pragma library" line and the CommonJS export at the end).
{
    sed -e '/^\.pragma library/d' -e '/^if (typeof module/,$d' "$HERE/../shared/contents/ui/prayer.js"
    echo 'export {METHODS, HANAFI, methodForCountry, compute, next};'
} > "$DEST/prayer.js"

glib-compile-schemas "$DEST/schemas"

if gnome-extensions enable "$UUID" 2>/dev/null; then
    echo "Dynamic Island installed and enabled."
    echo "If you updated it, log out and back in to load the new version."
else
    echo "Dynamic Island installed. Log out and back in, then run:"
    echo "    gnome-extensions enable $UUID"
fi
