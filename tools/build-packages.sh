#!/usr/bin/env bash
# Builds the store packages into dist/:
#   dynamic-island-plasma5-<version>.plasmoid   KDE Store, Plasma 5 widgets
#   dynamic-island-plasma6-<version>.plasmoid   KDE Store, Plasma 6 widgets
#   dynamic-island@eslam733.github.io.shell-extension.zip   extensions.gnome.org
set -euo pipefail

HERE="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$HERE/dist"
rm -rf "$DIST"
mkdir -p "$DIST"
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT

# ---------------------------------------------------------------- KDE Plasma
# The same merge install.sh does: shared code plus the files for that Plasma version.
for VER in 5 6; do
    VERSION=$(python3 -c "import json, sys; print(json.load(open(sys.argv[1]))['KPlugin']['Version'])" \
        "$HERE/plasma$VER/metadata.json")
    PKG="$BUILD/plasma$VER"
    mkdir -p "$PKG"
    cp -r "$HERE/shared/." "$HERE/plasma$VER/." "$PKG/"
    find "$PKG" -name '__pycache__' -prune -exec rm -rf {} +
    (cd "$PKG" && zip -qr "$DIST/dynamic-island-plasma$VER-$VERSION.plasmoid" .)
done

# ---------------------------------------------------------------- GNOME
# The prayer-time and calendar code is shared with the KDE build; turn it into ES modules
# like gnome/install.sh does, then let gnome-extensions pack the zip.
UUID=dynamic-island@eslam733.github.io
EXT="$BUILD/$UUID"
cp -r "$HERE/gnome/$UUID" "$EXT"
as_module() {
    {
        sed -e '/^\.pragma library/d' -e '/^if (typeof module/,$d' "$HERE/shared/contents/ui/$1"
        echo "export {$2};"
    } > "$EXT/$1"
}
as_module prayer.js 'METHODS, HANAFI, methodForCountry, compute, next'
as_module adhkar.js 'MORNING, EVENING, SHORT, TASBEEH, VERSES, CREDITS'
as_module adhkarRules.js 'windowAt, windowKey, shouldOffer, setFor, nextHourly, tap, tapPaused, skip, fontSizeFor'
as_module calendar.js 'meetings, parseLines, ownerFromUrl'
as_module hijri.js 'fromDate, format'
as_module islandStyle.js 'DEFAULT_FONT_SIZE, clampFontSize, fontScale, pillScale, pillAlpha, scalePx, scaleFont, compactHeight, scaledWidth, scaledPanelHeight, idleSideInfo'
python3 "$HERE/gnome/po/compile.py" "$EXT"   # locale/<lang>/LC_MESSAGES/dynamic-island.mo
EXTRA=()
for f in "$EXT"/*; do
    case "$(basename "$f")" in
        extension.js|prefs.js|metadata.json|stylesheet.css|schemas) ;;
        *) EXTRA+=(--extra-source="$f") ;;
    esac
done
gnome-extensions pack "$EXT" --force --out-dir="$DIST" "${EXTRA[@]}"

ls -l "$DIST"
