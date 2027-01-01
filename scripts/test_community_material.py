"""Check language parity, destinations and offline behavior of the workshop source."""
from collections import Counter
from html.parser import HTMLParser
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from pilot import community


class Inventory(HTMLParser):
    def __init__(self):
        super().__init__()
        self.tags = Counter()
        self.links = Counter()
        self.languages = {}
        self.disallowed = []
        self.body = []

    def handle_starttag(self, tag, attrs):
        data = dict(attrs)
        self.tags[tag] += 1
        if tag == "article":
            self.languages[data["id"]] = data["lang"]
        if tag == "a":
            self.links[data["href"]] += 1
        for name in data:
            if name.startswith("on") or name in {"src", "ping", "action", "data", "srcset"}:
                self.disallowed.append(name)

    def handle_data(self, value):
        self.body.append(value)


class ExerciseTests(unittest.TestCase):
    def test_only_the_agency_and_language_links(self):
        page = Inventory()
        page.feed(community.web())
        page.close()
        self.assertEqual(page.links, Counter({
            "#en": 1, "#es": 1, "tel:+18883339882": 2, "tel:+18883687238": 2,
            "https://www.utc.wa.gov/hiring-mover": 2,
            "https://www.fmcsa.dot.gov/protect-your-move": 2,
        }))
        self.assertEqual(page.languages, {"en": "en", "es": "es"})
        self.assertEqual(page.tags["details"], 2)
        self.assertEqual(page.tags["summary"], 2)
        self.assertEqual(page.disallowed, [])
        self.assertFalse(set(page.tags) & {"form", "input", "script", "iframe", "object", "embed", "video",
                                          "img", "link", "track", "source", "canvas", "audio"})
        self.assertNotRegex(community.CSS, r"@import|url\(")
        self.assertIn("default-src 'none'", community.web())

    def test_same_exercise_can_be_read_on_paper_and_in_plain_text(self):
        html = Inventory()
        html.feed(community.web())
        html.close()
        words = " ".join(html.body)
        for lang in community.COPIES:
            text = community.text_sheet(lang)
            for copy in [text, words]:
                for title, lines in lang["steps"]:
                    self.assertIn(title, copy)
                    self.assertIn(" ".join(lines), copy)
                for host, phone in community.CONTACTS:
                    self.assertIn(phone, copy)
                    self.assertIn(host, copy)
                for amount in ("$800", "$100", "$240"):
                    self.assertIn(amount, lang["answer"])
                    self.assertIn(amount, " ".join(lang["lines"]))
                self.assertIn(lang["answer"], copy)
                self.assertNotIn("Homer", copy)
            self.assertEqual(text.count("$ ______"), 3)
        self.assertIn("Borrador", community.ES["footer"])

    def test_workshop_build_has_only_the_expected_blank_resources(self):
        with TemporaryDirectory() as scratch:
            folder = Path(scratch) / "exercise"
            community.pack(folder)
            self.assertEqual({f.name for f in folder.iterdir()},
                             {"Practice-en.txt", "Practice-es.txt", community.WEB_NAME})
            self.assertEqual((folder / community.WEB_NAME).read_text(encoding="utf-8"), community.web())
            for data in community.COPIES:
                target = folder / ("Practice-" + data["lang"] + ".txt")
                self.assertEqual(target.read_text(encoding="utf-8"), community.text_sheet(data))


if __name__ == "__main__":
    unittest.main()
