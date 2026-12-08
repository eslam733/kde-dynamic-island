"""The Windows build bundles exactly the Breeze icons the island's QML names (tools/collect-icons.py)."""
import importlib.util
import os
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPT = os.path.join(ROOT, "tools", "collect-icons.py")
ICONS = os.path.join(ROOT, "windows", "icons")


def load():
    spec = importlib.util.spec_from_file_location("collect_icons", SCRIPT)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class WindowsIconsTest(unittest.TestCase):
    @unittest.skipUnless(os.path.isdir("/usr/share/icons/breeze-dark"), "needs the Breeze icons installed")
    def test_every_literal_icon_is_bundled(self):
        names = load().wanted_names([os.path.join(ROOT, "shared", "contents", "ui"),
                                     os.path.join(ROOT, "windows", "qml"),
                                     os.path.join(ROOT, "windows", "shims", "kirigami"),
                                     os.path.join(ROOT, "windows", "src")])
        bundled = {f[:-4] for f in os.listdir(ICONS) if f.endswith(".svg")}
        for name in ("media-playback-start", "audio-volume-high", "media-album-cover",
                     "application-x-executable", "chronometer"):
            self.assertIn(name, names)
        missing = sorted(n for n in names if load().is_icon_name(n) and n not in bundled)
        self.assertEqual(missing, [])

    def test_no_unused_icons(self):
        module = load()
        names = module.wanted_names([os.path.join(ROOT, "shared", "contents", "ui"),
                                     os.path.join(ROOT, "windows", "qml"),
                                     os.path.join(ROOT, "windows", "shims", "kirigami"),
                                     os.path.join(ROOT, "windows", "src")])
        bundled = {f[:-4] for f in os.listdir(ICONS) if f.endswith(".svg")}
        self.assertEqual(sorted(bundled - names), [])

    def test_icons_are_svg_files_not_links(self):
        for f in os.listdir(ICONS):
            if not f.endswith(".svg"):
                continue
            path = os.path.join(ICONS, f)
            self.assertFalse(os.path.islink(path), f)
            with open(path, encoding="utf-8") as handle:
                self.assertIn("<svg", handle.read(4096), f)


if __name__ == "__main__":
    unittest.main()
