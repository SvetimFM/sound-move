"""Verification for the host's offline, uncoached guide exercises."""
from collections import Counter
from html.parser import HTMLParser
from pathlib import Path
import unittest

from pilot import first_use as cards, owner_book, owner_packet


class Prompt(HTMLParser):
    def __init__(self, html):
        super().__init__()
        self.tags = Counter()
        self.paragraphs = []
        self.attrs = []
        self.lang = None
        self.heading = None
        self.in_paragraph = self.in_title = False
        self.feed(html)
        self.close()

    def handle_starttag(self, name, pairs):
        self.tags[name] += 1
        self.attrs += [key for key, _ in pairs]
        if name == "html":
            self.lang = dict(pairs).get("lang")
        if name == "h1":
            self.heading = ""
            self.in_title = True
        if name == "p":
            self.paragraphs.append("")
            self.in_paragraph = True

    def handle_data(self, value):
        if self.in_title:
            self.heading += value
        if self.in_paragraph:
            self.paragraphs[-1] += value

    def handle_endtag(self, name):
        if name == "h1":
            self.in_title = False
        if name == "p":
            self.in_paragraph = False


class SeparateQuestions(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.raw = (cards.ROOT / cards.SOURCE).read_text()
        cls.files = cards.cards()

    def test_only_the_two_phone_exercises_have_a_second_language(self):
        names = set(self.files)
        short = {Path(n).name for n in names}
        self.assertEqual(short, {f"{letter}-en.html" for letter in "ABCDEFGH"} | {"A-es.html", "G-es.html"})
        self.assertEqual(names, cards.expected())
        self.assertTrue(names <= owner_packet.expected())
        self.assertFalse(names & set(owner_packet.CHOICES))
        self.assertIn("FirstUse.html", owner_book.home_page())
        self.assertIn("First attempt without hints", owner_book.home_page())
        self.assertNotIn(cards.DEMO, owner_book.home_page())

    def test_exact_task_after_consent_with_no_rubric_links_or_data_collection(self):
        for letter, lang, name in cards.SET:
            with self.subTest(card=letter, lang=lang):
                html = self.files[cards.DIRECTORY + cards.filename(letter, lang)].decode()
                view = Prompt(html)
                self.assertEqual(view.lang, lang)
                self.assertEqual(view.heading, name)
                self.assertEqual(view.tags["h1"], 1)
                self.assertEqual(view.tags["main"], 1)
                self.assertEqual(view.tags["p"], 2)
                self.assertFalse(set(view.tags) - {"html", "head", "meta", "title", "style", "body",
                                                   "main", "header", "span", "h1", "p", "code"})
                self.assertFalse(any(k in {"href", "src", "action"} or k.startswith("on") for k in view.attrs))
                self.assertIn("default-src 'none'", html)
                self.assertIn("telephone=no", html)
                self.assertIn("@media print", html)
                self.assertIn("prefers-color-scheme:dark", html)
                self.assertIn("forced-colors:active", html)
                self.assertNotRegex(html, r"(?i)url\(|https?:|mailto:|tel:|@import|[0-9]{3}-[0-9]{4}|[\u202a-\u202e]")
                self.assertNotIn("observer", html.lower())
                self.assertNotIn("1-888", html)
                self.assertNotIn("What demonstrates success", html)
                self.assertNotIn("16 fewer", html)
                self.assertNotIn("$5,380", html)
                self.assertNotIn("Office dispute", html)
                first = self.raw.split(f"### {letter} · {name}\n\n", 1)[1].split("\n\n", 1)[0]
                self.assertEqual(view.paragraphs[1], " ".join(first.replace("`", "").split()))
                self.assertEqual(view.tags["code"], int(letter == "F"))
                self.assertEqual(cards.DEMO in html, letter == "F")
                for part in (["stop at any time", "No calls", "websites closed"] if lang == "en"
                             else ["parar cuando quieras", "No hagas llamadas", "ni abras sitios web"]):
                    self.assertIn(part, view.paragraphs[0])

    def test_no_extra_question_missing_language_reordered_prompt_or_spilled_notes(self):
        for old, new in [
            (cards.TOP, cards.TOP + "\n\n" + cards.TOP),
            (cards.BOTTOM, "More questions"),
            ("### A · Sin computadora", "### A · No computer"),
            ("### E · The bill", "### D · The bill"),
            ("A one-page estimate", "A one-page estimate\n\nExtra instructions."),
            ("Try the example", "<b>Try</b> the example"),
            ("Try the example", "Try https://example.invalid"),
            ("Try the example", "Try the example\n\nObserver notes"),
            ("Fictional chair rehearsal only 28", "different passphrase"),
            ("---\n\n## For the observer only", "Score\n\n## For the observer only"),
        ]:
            with self.subTest(marker=old), self.assertRaises(ValueError):
                self.assertIn(old, self.raw)
                cards.questions(self.raw.replace(old, new, 1))

    def test_original_prompts_only_in_the_blank_owner_packet(self):
        cards.check(self.files)
        keys = list(self.files)
        for i, key in enumerate(keys):
            for changed in [self.files[key] + b"observation", self.files[keys[i-1]], b""]:
                with self.subTest(card=key), self.assertRaises(ValueError):
                    cards.check(self.files | {key: changed})
            with self.assertRaises(ValueError):
                cards.check({k: v for k, v in self.files.items() if k != key})

    def test_host_link_names_and_language_are_explicit(self):
        start = '<h3 id="a--no-computer">'
        end = '<h2 id="for-the-observer-only">'
        body = start + "question" + ('<h3 id="x">' * 9) + end + "key"
        result = cards.launcher(body)
        self.assertNotIn('id="a--no-computer"', result)
        self.assertIn(end + "key", result)
        self.assertEqual(result.count("../Prompts/"), 10)
        for letter, lang, title in cards.SET:
            self.assertIn(f'<a href="../Prompts/{letter}-{lang}.html" lang="{lang}">{letter} · {title}</a>', result)
        for value in (end, start, end + start, start + end, body + end, start + body):
            with self.assertRaises(ValueError):
                cards.launcher(value)


if __name__ == "__main__":
    unittest.main()
