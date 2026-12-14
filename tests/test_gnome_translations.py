"""Checks the GNOME extension's Brazilian Portuguese catalog (gnome/po) and its compiler."""
import gettext
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
EXTENSION = ROOT / "gnome" / "dynamic-island@eslam733.github.io"
PO = ROOT / "gnome" / "po" / "pt_BR.po"
COMPILE = ROOT / "gnome" / "po" / "compile.py"

STRING = r"""(?:'(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*")"""
JOINED = STRING + r"(?:\s*\+\s*" + STRING + r")*"


def js_text(literals):
    """The value of one or more joined JS string literals ('a' + 'b')."""
    out = ""
    for part in re.findall(STRING, literals):
        quote, body = part[0], part[1:-1]
        out += body.replace("\\" + quote, quote).replace("\\n", "\n").replace("\\\\", "\\")
    return out


def translatable():
    """Every string the extension passes to _() or ngettext() (singular forms)."""
    found = set()
    for path in EXTENSION.rglob("*.js"):
        code = path.read_text(encoding="utf8")
        found |= {js_text(m) for m in re.findall(r"(?<![\w.])_\(\s*(" + JOINED + r")\s*\)", code)}
        found |= {js_text(m) for m in re.findall(r"ngettext\(\s*(" + JOINED + r")\s*,", code)}
    return found


class GnomeTranslationsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        subprocess.run([sys.executable, str(COMPILE), cls.tmp.name], check=True)
        mo = pathlib.Path(cls.tmp.name, "locale", "pt_BR", "LC_MESSAGES", "dynamic-island.mo")
        with mo.open("rb") as f:
            cls.pt = gettext.GNUTranslations(f)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_every_string_in_the_extension_is_translated(self):
        missing = sorted(text for text in translatable() if self.pt.gettext(text) == text
                         and text not in {"Dynamic Island", "Tasbeeh", "Dhikr", "Adhkar", "adhkar", "Pixels", "%d min"})
        self.assertEqual(missing, [])

    def test_plural_forms_follow_brazilian_rules(self):
        self.assertEqual(self.pt.ngettext("%d notification", "%d notifications", 1), "%d notificação")
        self.assertEqual(self.pt.ngettext("%d notification", "%d notifications", 3), "%d notificações")

    def test_placeholders_survive_translation(self):
        self.assertEqual(self.pt.gettext("in %dh %dm"), "em %dh %dm")
        self.assertEqual(self.pt.gettext("%d%% left"), "%d%% restante")

    def test_other_portuguese_locales_get_the_same_catalog(self):
        self.assertTrue(pathlib.Path(self.tmp.name, "locale", "pt", "LC_MESSAGES", "dynamic-island.mo").exists())

    def test_catalog_has_no_duplicate_entries(self):
        ids = re.findall(r'^msgid (".*")$', PO.read_text(encoding="utf8"), re.M)
        self.assertEqual(len(ids), len(set(ids)))


if __name__ == "__main__":
    unittest.main()
