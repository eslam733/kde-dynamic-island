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

# The prayer-time math and the calendar reader are shared with the KDE build: turn each QML
# JavaScript library into an ES module (drop the ".pragma library" line and the CommonJS export
# at the end). Usage: as_module <file in shared/contents/ui> <names to export>
as_module() {
    {
        sed -e '/^\.pragma library/d' -e '/^if (typeof module/,$d' "$HERE/../shared/contents/ui/$1"
        echo "export {$2};"
    } > "$DEST/$1"
}
as_module prayer.js 'METHODS, HANAFI, methodForCountry, compute, next'
as_module adhkar.js 'MORNING, EVENING, SHORT, TASBEEH, VERSES, CREDITS'
as_module adhkarRules.js 'windowAt, windowKey, shouldOffer, setFor, nextHourly, tap, tapPaused, skip, fontSizeFor'
as_module calendar.js 'meetings, parseLines, ownerFromUrl'
as_module hijri.js 'fromDate, format'
as_module islandStyle.js 'DEFAULT_FONT_SIZE, clampFontSize, fontScale, pillScale, pillAlpha, scalePx, scaleFont, compactHeight, scaledWidth, scaledPanelHeight, idleSideInfo'

glib-compile-schemas "$DEST/schemas"

# Translations (Brazilian Portuguese): compile gnome/po/*.po into the extension's locale folder.
if command -v python3 >/dev/null; then
    python3 "$HERE/po/compile.py" "$DEST"
else
    echo "python3 was not found, so the island stays in English." >&2
fi

if gnome-extensions enable "$UUID" 2>/dev/null; then
    echo "Dynamic Island installed and enabled."
    echo "If you updated it, log out and back in to load the new version."
else
    echo "Dynamic Island installed. Log out and back in, then run:"
    echo "    gnome-extensions enable $UUID"
fi
