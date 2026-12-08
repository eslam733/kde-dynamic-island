"""Checks the generated adhkar data (shared/contents/ui/adhkar.js) against its sources."""
import json
import os
import subprocess
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "shared", "contents", "ui", "adhkar.js")
BUILD = os.path.join(ROOT, "tools", "adhkar", "build.py")
QURAN = os.path.join(ROOT, "tools", "adhkar", "sources", "quran-simple.txt")
ARABIC_DIGITS = str.maketrans("0123456789", "٠١٢٣٤٥٦٧٨٩")

LOADER = r"""
const fs = require("fs"), vm = require("vm");
const code = fs.readFileSync(process.argv[1], "utf8").replace(/^\.pragma library\s*$/m, "");
const box = {};
vm.runInNewContext(code, box);
const names = ["MORNING", "EVENING", "SHORT", "TASBEEH", "VERSES", "CREDITS"];
process.stdout.write(JSON.stringify(Object.fromEntries(names.map(n => [n, box[n]]))));
"""


def load_data():
    out = subprocess.run(["node", "-e", LOADER, DATA], capture_output=True, text=True, check=True)
    return json.loads(out.stdout)


def quran_lines():
    lines = {}
    with open(QURAN, encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split("|", 2)
            if len(parts) == 3 and parts[0].isdigit():
                lines[(int(parts[0]), int(parts[1]))] = parts[2]
    return lines


class AdhkarDataTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data = load_data()

    def test_morning_and_evening_sets_follow_the_collection_types(self):
        self.assertEqual(len(self.data["MORNING"]), 26)
        self.assertEqual(len(self.data["EVENING"]), 24)

    def test_hourly_pool_size(self):
        self.assertGreaterEqual(len(self.data["SHORT"]), 6)
        self.assertLessEqual(len(self.data["SHORT"]), 8)

    def test_every_dhikr_has_text_and_a_positive_count(self):
        for name in ("MORNING", "EVENING", "SHORT", "TASBEEH"):
            for item in self.data[name]:
                self.assertTrue(item["text"].strip(), name)
                self.assertGreaterEqual(item["count"], 1, name)
                self.assertTrue(item["countLabel"].strip(), name)

    def test_tasbeeh_makes_one_hundred(self):
        self.assertEqual([i["count"] for i in self.data["TASBEEH"]], [33, 33, 33, 1])

    def test_verses_are_tanzil_text_character_for_character(self):
        lines = quran_lines()
        verses = self.data["VERSES"]
        self.assertGreaterEqual(len(verses), 35)
        for v in verses:
            numbers = range(v["ayah"], v["ayahEnd"] + 1)
            parts = [lines[(v["sura"], n)] for n in numbers]
            expected = " ".join(text + (" ﴿%s﴾" % str(n).translate(ARABIC_DIGITS) if n != v["ayahEnd"] else "")
                                for text, n in zip(parts, numbers))
            self.assertEqual(v["text"], expected, "%d:%d" % (v["sura"], v["ayah"]))
            self.assertTrue(v["surah"].strip())

    def test_credits_name_both_sources(self):
        joined = " ".join(self.data["CREDITS"])
        self.assertIn("tanzil.net", joined)
        self.assertIn("Morning-And-Evening-Adhkar-DB", joined)

    def test_review_file_carries_tanzil_notice(self):
        with open(os.path.join(ROOT, "docs", "adhkar-review.md"), encoding="utf-8") as f:
            review = f.read()
        self.assertIn("PLEASE DO NOT REMOVE OR CHANGE THIS COPYRIGHT BLOCK", review)
        self.assertIn("https://tanzil.net", review)

    def test_generated_files_are_up_to_date(self):
        result = subprocess.run([sys.executable, BUILD, "--check"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
