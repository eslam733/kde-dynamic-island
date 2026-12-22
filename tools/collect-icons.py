#!/usr/bin/env python3
"""Copies the Breeze icons the island's QML names into windows/icons/ (one SVG per name).

Usage: tools/collect-icons.py OUT_DIR QML_DIR [QML_DIR ...]
Every string literal that looks like an icon name ("media-playback-start", "chronometer") and
exists in the installed Breeze theme is copied, links resolved, light-on-dark variant first.
"""
import os
import re
import shutil
import sys

THEMES = ["/usr/share/icons/breeze-dark", "/usr/share/icons/breeze"]
CONTEXTS = ["actions", "status", "devices", "apps", "places", "mimetypes", "categories",
            "preferences", "emblems"]
SIZES = ["22", "24", "32", "48", "64", "symbolic", "16"]
# Names the shared QML uses that Breeze lacks; KDE falls back to a generic icon, Windows gets these.
ALIASES = {"battery-charging": "battery-full-charging"}
LITERAL = re.compile(r'"([a-z][a-z0-9]*(?:-[a-z0-9]+)*)"')


def candidates(dirs):
    names = set()
    for d in dirs:
        for name in sorted(os.listdir(d)):
            if name.endswith((".qml", ".js", ".cpp")):
                with open(os.path.join(d, name), encoding="utf-8") as f:
                    names.update(LITERAL.findall(f.read()))
    return names


def find_icon(name):
    """The icon file for `name`, using the freedesktop fallback ("a-b-c", then "a-b", then "a")."""
    parts = name.split("-")
    for end in range(len(parts), 0, -1):
        path = find_exact("-".join(parts[:end]))
        if path:
            return path
    return None


def find_exact(name):
    for theme in THEMES:
        for context in CONTEXTS:
            for size in SIZES:
                path = os.path.join(theme, context, size, name + ".svg")
                if os.path.exists(path):
                    return os.path.realpath(path)
    return None


def is_icon_name(name):
    # Only names that exist themselves or as a hyphenated fallback ("network-wireless-off" ->
    # "network-wireless"); one-word fallbacks would match ordinary words like "none".
    return name in ALIASES or find_exact(name) is not None or ("-" in name and find_icon(name) is not None
                                            and find_icon(name) != find_exact(name.split("-")[0]))


def wanted_names(dirs):
    """Icon names used in the QML: every literal that is a Breeze icon, or already bundled."""
    bundled_dir = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "windows", "icons")
    bundled = {f[:-4] for f in os.listdir(bundled_dir)} if os.path.isdir(bundled_dir) else set()
    return {n for n in candidates(dirs) if n in bundled or is_icon_name(n)}


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    out, dirs = sys.argv[1], sys.argv[2:]
    os.makedirs(out, exist_ok=True)
    for old in os.listdir(out):
        if old.endswith(".svg"):
            os.remove(os.path.join(out, old))
    copied = 0
    for name in sorted(candidates(dirs)):
        path = find_icon(ALIASES.get(name, name)) if is_icon_name(name) else None
        if path:
            shutil.copyfile(path, os.path.join(out, name + ".svg"))
            copied += 1
    print("copied %d icons to %s" % (copied, out))


if __name__ == "__main__":
    main()
